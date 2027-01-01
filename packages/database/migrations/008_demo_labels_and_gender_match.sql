-- Labels demo listings, and makes the gender part of the match score depend on
-- who is looking. Run in the Supabase SQL editor before deploying the matching
-- app version. Safe to re-run.

-- ============================================================
-- 1. Demo listings say so on the site.
-- ============================================================
ALTER TABLE public.listings ADD COLUMN IF NOT EXISTS is_demo boolean NOT NULL DEFAULT false;

UPDATE public.listings l SET is_demo = true
FROM public.profiles p
WHERE p.id = l.user_id
  AND (
    p.school_email IN ('demo-chestnut@example.com', 'demo-mark@example.com', 'demo-standard@example.com')
    OR l.id = 'b95ee322-a91b-4a87-a991-46bd1974585a' -- "Room in a 4BR on Chestnut St"
  );

-- ============================================================
-- 2. A renter's gender, if they choose to give it. It has its own table because
--    hosts can read renter_preferences, and they shouldn't see this. Only the
--    renter can read it. The feeds below use it for the score and don't return it.
-- ============================================================
CREATE TABLE IF NOT EXISTS public.renter_genders (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  gender text NOT NULL CHECK (gender IN ('female', 'male', 'nonbinary'))
);

ALTER TABLE public.renter_genders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.renter_genders FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.renter_genders TO authenticated;

DROP POLICY IF EXISTS "Renters manage their own gender" ON public.renter_genders;
CREATE POLICY "Renters manage their own gender" ON public.renter_genders
  FOR ALL TO authenticated
  USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- ============================================================
-- 3. Every "women only" or "men only" listing used to score 0.5 for everyone.
--    How well a listing's rule fits a renter, from 0 to 1:
--      open to anyone     1, or 0.5 if the renter wants a single-gender home
--      women or men only  1 if that's them (0.5 if they want co-ed), 0 if it isn't
--      non-binary preferred  1 if that's them, otherwise 0.5
--      gender not given   0.5 for anything that isn't open to everyone
-- ============================================================
CREATE OR REPLACE FUNCTION public.gender_fit(listing_rule text, renter_gender text, renter_env text)
RETURNS numeric
LANGUAGE sql IMMUTABLE
SET search_path = public
AS $$
  SELECT CASE
    WHEN listing_rule = 'any' THEN CASE WHEN renter_env = 'single' THEN 0.5 ELSE 1.0 END
    WHEN renter_gender IS NULL THEN 0.5
    WHEN listing_rule = 'nonbinary' THEN CASE WHEN renter_gender = 'nonbinary' THEN 1.0 ELSE 0.5 END
    WHEN listing_rule <> renter_gender THEN 0.0
    WHEN renter_env = 'coed' THEN 0.5
    ELSE 1.0
  END
$$;

-- ============================================================
-- 4. Same feeds as before, using gender_fit. The renter feed also returns
--    is_demo, and changing what it returns means dropping it first.
-- ============================================================
DROP FUNCTION IF EXISTS public.get_renter_feed(uuid, integer, integer);
CREATE OR REPLACE FUNCTION public.get_renter_feed(p_user_id uuid, p_limit integer DEFAULT 20, p_offset integer DEFAULT 0)
RETURNS TABLE (
  id uuid, user_id uuid, title text, description text, rent integer,
  deposit integer, utilities_included boolean, unit_type text, furnished boolean,
  bedrooms integer, bathrooms numeric, start_date date, end_date date,
  address text, lat numeric, lng numeric, gender_preference text,
  existing_roommates integer, roommate_genders text[], house_rules jsonb,
  image_urls text[], active boolean, created_at timestamptz, is_demo boolean, match_score numeric
)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_prefs renter_preferences;
  v_gender text;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'not allowed';
  END IF;

  SELECT * INTO v_prefs FROM public.renter_preferences rp WHERE rp.user_id = p_user_id;
  SELECT g.gender INTO v_gender FROM public.renter_genders g WHERE g.user_id = p_user_id;

  RETURN QUERY
  SELECT
    l.id, l.user_id, l.title, l.description, l.rent,
    l.deposit, l.utilities_included, l.unit_type, l.furnished,
    l.bedrooms, l.bathrooms, l.start_date, l.end_date,
    l.address, l.lat, l.lng, l.gender_preference,
    l.existing_roommates, l.roommate_genders, l.house_rules,
    l.image_urls, l.active, l.created_at, l.is_demo,
    CASE WHEN v_prefs IS NULL THEN 0.5
    ELSE (
      COALESCE(lmw.w_budget, 0.30) * CASE WHEN v_prefs.rent_max >= l.rent THEN 1.0 ELSE 0.0 END +
      COALESCE(lmw.w_dates, 0.25) * public.date_fit(v_prefs.move_in_earliest, v_prefs.move_out_latest, l.start_date, l.end_date) +
      COALESCE(lmw.w_gender, 0.20) * public.gender_fit(l.gender_preference, v_gender, v_prefs.gender_env) +
      COALESCE(lmw.w_unit_type, 0.15) * CASE
        WHEN COALESCE(cardinality(v_prefs.unit_type_pref), 0) = 0 THEN 0.5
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
  WHERE l.active = true AND l.end_date >= current_date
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
      COALESCE(v_weights.w_dates, 0.25) * public.date_fit(rp.move_in_earliest, rp.move_out_latest, v_listing.start_date, v_listing.end_date) +
      COALESCE(v_weights.w_gender, 0.20) * public.gender_fit(v_listing.gender_preference, g.gender, rp.gender_env) +
      COALESCE(v_weights.w_unit_type, 0.15) * CASE
        WHEN array_length(rp.unit_type_pref, 1) = 0 OR rp.unit_type_pref IS NULL THEN 0.5
        WHEN v_listing.unit_type = ANY(rp.unit_type_pref) THEN 1.0
        ELSE 0.0
      END +
      COALESCE(v_weights.w_amenities, 0.10) * 0.5
    )::numeric AS match_score
  FROM public.renter_preferences rp
  LEFT JOIN public.renter_genders g ON g.user_id = rp.user_id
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
