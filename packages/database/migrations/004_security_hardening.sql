-- Security hardening. Run in the Supabase SQL editor.
-- Safe to re-run.

-- ============================================================
-- 1. Profiles (with school emails) were readable by anyone, even logged out.
--    Only signed-in users may read them now.
-- ============================================================
DROP POLICY IF EXISTS "Profiles are publicly viewable" ON public.profiles;
DROP POLICY IF EXISTS "Signed-in users can view profiles" ON public.profiles;
CREATE POLICY "Signed-in users can view profiles" ON public.profiles
  FOR SELECT TO authenticated USING (true);

-- ============================================================
-- 2. Users could edit their own `verified`, `role` and `school_email`,
--    e.g. mark themselves verified. Lock those columns for regular users.
-- ============================================================
CREATE OR REPLACE FUNCTION public.protect_profile_fields()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.verified := OLD.verified;
    NEW.role := OLD.role;
    NEW.school_email := OLD.school_email;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_profile_fields ON public.profiles;
CREATE TRIGGER protect_profile_fields
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.protect_profile_fields();

-- ============================================================
-- 3. Anyone could insert match weights for any listing.
--    The listing trigger creates them itself, so no insert policy is needed.
-- ============================================================
DROP POLICY IF EXISTS "System can insert weights" ON public.listing_match_weights;

-- ============================================================
-- 4. Feed functions trusted the caller-supplied p_user_id, so anyone could
--    ask for another user's feed (and read every renter's preferences).
--    They now only work for the signed-in user. Also fixes get_lister_feed's
--    "column reference id is ambiguous" error.
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_renter_feed(p_user_id uuid, p_limit integer DEFAULT 20, p_offset integer DEFAULT 0)
RETURNS TABLE (
  id uuid, user_id uuid, title text, description text, rent integer,
  deposit integer, utilities_included boolean, unit_type text, furnished boolean,
  bedrooms integer, bathrooms numeric, start_date date, end_date date,
  address text, lat numeric, lng numeric, gender_preference text,
  existing_roommates integer, roommate_genders text[], house_rules jsonb,
  image_urls text[], active boolean, created_at timestamptz, match_score numeric
)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_prefs renter_preferences;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'not allowed';
  END IF;

  SELECT * INTO v_prefs FROM public.renter_preferences rp WHERE rp.user_id = p_user_id;

  RETURN QUERY
  SELECT
    l.id, l.user_id, l.title, l.description, l.rent,
    l.deposit, l.utilities_included, l.unit_type, l.furnished,
    l.bedrooms, l.bathrooms, l.start_date, l.end_date,
    l.address, l.lat, l.lng, l.gender_preference,
    l.existing_roommates, l.roommate_genders, l.house_rules,
    l.image_urls, l.active, l.created_at,
    CASE WHEN v_prefs IS NULL THEN 0.5
    ELSE (
      COALESCE(lmw.w_budget, 0.30) * CASE WHEN v_prefs.rent_max >= l.rent THEN 1.0 ELSE 0.0 END +
      COALESCE(lmw.w_dates, 0.25) * CASE
        WHEN v_prefs.move_in_earliest IS NULL OR v_prefs.move_out_latest IS NULL THEN 0.5
        WHEN l.start_date <= v_prefs.move_in_latest AND l.end_date >= v_prefs.move_out_earliest THEN 1.0
        ELSE 0.0
      END +
      COALESCE(lmw.w_gender, 0.20) * CASE
        WHEN l.gender_preference = 'any' THEN 1.0
        WHEN v_prefs.gender_env = 'no_preference' THEN 0.5
        ELSE 0.5
      END +
      COALESCE(lmw.w_unit_type, 0.15) * CASE
        WHEN array_length(v_prefs.unit_type_pref, 1) = 0 THEN 0.5
        WHEN l.unit_type = ANY(v_prefs.unit_type_pref) THEN 1.0
        ELSE 0.0
      END +
      COALESCE(lmw.w_amenities, 0.10) * CASE
        WHEN array_length(v_prefs.amenities, 1) = 0 OR array_length(v_prefs.amenities, 1) IS NULL THEN 0.5
        ELSE (
          SELECT COUNT(*)::numeric / GREATEST(array_length(v_prefs.amenities, 1), 1)
          FROM unnest(v_prefs.amenities) a
          WHERE a = ANY(ARRAY[
            CASE WHEN l.furnished THEN 'furnished' END,
            CASE WHEN (l.house_rules->>'pets')::boolean THEN 'pet_friendly' END
          ])
        )
      END
    )
    END::numeric AS match_score
  FROM public.listings l
  LEFT JOIN public.listing_match_weights lmw ON lmw.listing_id = l.id
  WHERE l.active = true
  ORDER BY match_score DESC
  LIMIT p_limit
  OFFSET p_offset;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_lister_feed(p_user_id uuid, p_listing_id uuid, p_limit integer DEFAULT 20, p_offset integer DEFAULT 0)
RETURNS TABLE (
  id uuid, user_id uuid, rent_min integer, rent_max integer,
  move_in_earliest date, move_in_latest date, move_out_earliest date, move_out_latest date,
  unit_type_pref text[], gender_env text, roommates_max integer,
  amenities text[], campus_radius_km numeric, bio text, match_score numeric
)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_listing listings;
  v_weights listing_match_weights;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'not allowed';
  END IF;

  SELECT * INTO v_listing FROM public.listings li WHERE li.id = p_listing_id AND li.user_id = p_user_id;
  IF v_listing IS NULL THEN RETURN; END IF;

  SELECT * INTO v_weights FROM public.listing_match_weights w WHERE w.listing_id = p_listing_id;

  RETURN QUERY
  SELECT
    rp.id, rp.user_id, rp.rent_min, rp.rent_max,
    rp.move_in_earliest, rp.move_in_latest, rp.move_out_earliest, rp.move_out_latest,
    rp.unit_type_pref, rp.gender_env, rp.roommates_max,
    rp.amenities, rp.campus_radius_km, rp.bio,
    (
      COALESCE(v_weights.w_budget, 0.30) * CASE WHEN rp.rent_max >= v_listing.rent THEN 1.0 ELSE 0.0 END +
      COALESCE(v_weights.w_dates, 0.25) * CASE
        WHEN rp.move_in_earliest IS NULL OR rp.move_out_latest IS NULL THEN 0.5
        WHEN v_listing.start_date <= rp.move_in_latest AND v_listing.end_date >= rp.move_out_earliest THEN 1.0
        ELSE 0.0
      END +
      COALESCE(v_weights.w_gender, 0.20) * CASE
        WHEN v_listing.gender_preference = 'any' THEN 1.0
        WHEN rp.gender_env = 'no_preference' THEN 0.5
        ELSE 0.5
      END +
      COALESCE(v_weights.w_unit_type, 0.15) * CASE
        WHEN array_length(rp.unit_type_pref, 1) = 0 OR rp.unit_type_pref IS NULL THEN 0.5
        WHEN v_listing.unit_type = ANY(rp.unit_type_pref) THEN 1.0
        ELSE 0.0
      END +
      COALESCE(v_weights.w_amenities, 0.10) * 0.5
    )::numeric AS match_score
  FROM public.renter_preferences rp
  WHERE rp.user_id != p_user_id
  ORDER BY match_score DESC
  LIMIT p_limit
  OFFSET p_offset;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_renter_feed(uuid, integer, integer) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.get_lister_feed(uuid, uuid, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_renter_feed(uuid, integer, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_lister_feed(uuid, uuid, integer, integer) TO authenticated;

-- ============================================================
-- 5. Pin search_path on the trigger functions (Supabase Security Advisor
--    "Function Search Path Mutable" warning).
-- ============================================================
ALTER FUNCTION public.handle_new_user() SET search_path = public;
ALTER FUNCTION public.handle_user_email_confirmed() SET search_path = public;
ALTER FUNCTION public.handle_new_listing() SET search_path = public;
ALTER FUNCTION public.handle_new_message() SET search_path = public;
