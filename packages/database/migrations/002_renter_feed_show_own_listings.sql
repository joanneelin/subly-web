-- Allow users to see their own listings in the renter feed
CREATE OR REPLACE FUNCTION public.get_renter_feed(p_user_id uuid, p_limit integer DEFAULT 20, p_offset integer DEFAULT 0)
RETURNS TABLE (
  id uuid, user_id uuid, title text, description text, rent integer,
  deposit integer, utilities_included boolean, unit_type text, furnished boolean,
  bedrooms integer, bathrooms numeric, start_date date, end_date date,
  address text, lat numeric, lng numeric, gender_preference text,
  existing_roommates integer, roommate_genders text[], house_rules jsonb,
  image_urls text[], active boolean, created_at timestamptz, match_score numeric
)
LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  v_prefs renter_preferences;
  v_weights listing_match_weights;
BEGIN
  SELECT * INTO v_prefs FROM public.renter_preferences WHERE user_id = p_user_id;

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
