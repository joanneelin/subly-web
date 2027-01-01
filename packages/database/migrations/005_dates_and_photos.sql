-- Date matching, hiding ended listings, and host photo uploads.
-- Run in the Supabase SQL editor. Safe to re-run.

-- ============================================================
-- 1. Dates never counted in the match score: it needed move_in_latest and
--    move_out_earliest, which no form asks for. Score the share of the
--    renter's stay that the lease covers instead (0 to 1).
-- ============================================================
CREATE OR REPLACE FUNCTION public.date_fit(want_start date, want_end date, lease_start date, lease_end date)
RETURNS numeric
LANGUAGE sql IMMUTABLE
SET search_path = public
AS $$
  SELECT CASE
    WHEN want_start IS NULL OR want_end IS NULL OR want_end < want_start THEN 0.5
    ELSE GREATEST(LEAST(want_end, lease_end) - GREATEST(want_start, lease_start) + 1, 0)::numeric
         / (want_end - want_start + 1)
  END
$$;

-- ============================================================
-- 2. Same feeds as before, using date_fit. The renter feed also skips
--    listings that have ended, and having no unit type preference now
--    counts as neutral instead of a mismatch.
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
      COALESCE(lmw.w_dates, 0.25) * public.date_fit(v_prefs.move_in_earliest, v_prefs.move_out_latest, l.start_date, l.end_date) +
      COALESCE(lmw.w_gender, 0.20) * CASE
        WHEN l.gender_preference = 'any' THEN 1.0
        WHEN v_prefs.gender_env = 'no_preference' THEN 0.5
        ELSE 0.5
      END +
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

-- ============================================================
-- 3. Hosts can upload photos, only into a folder named after their user id.
--    Anyone can view them, like the listings themselves.
-- ============================================================
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('listing-photos', 'listing-photos', true, 10485760, ARRAY['image/jpeg', 'image/png', 'image/webp'])
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Hosts can upload their own listing photos" ON storage.objects;
CREATE POLICY "Hosts can upload their own listing photos" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'listing-photos' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "Hosts can see their own listing photos" ON storage.objects;
CREATE POLICY "Hosts can see their own listing photos" ON storage.objects
  FOR SELECT TO authenticated
  USING (bucket_id = 'listing-photos' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS "Hosts can delete their own listing photos" ON storage.objects;
CREATE POLICY "Hosts can delete their own listing photos" ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'listing-photos' AND (storage.foldername(name))[1] = auth.uid()::text);
