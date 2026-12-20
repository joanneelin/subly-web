-- SubletU Initial Schema Migration
-- Run this in your Supabase SQL editor

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================
-- PROFILES
-- ============================================================
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid REFERENCES auth.users(id) ON DELETE CASCADE PRIMARY KEY,
  role text[] NOT NULL DEFAULT ARRAY['renter'],
  full_name text NOT NULL DEFAULT '',
  avatar_url text,
  school_email text UNIQUE NOT NULL DEFAULT '',
  school_year text,
  major text,
  verified boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Auto-create profile on user signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger AS $$
BEGIN
  INSERT INTO public.profiles (id, school_email, verified)
  VALUES (NEW.id, NEW.email, NEW.email_confirmed_at IS NOT NULL)
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Mark profile verified when email is confirmed
CREATE OR REPLACE FUNCTION public.handle_user_email_confirmed()
RETURNS trigger AS $$
BEGIN
  IF NEW.email_confirmed_at IS NOT NULL AND OLD.email_confirmed_at IS NULL THEN
    UPDATE public.profiles SET verified = true WHERE id = NEW.id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_updated ON auth.users;
CREATE TRIGGER on_auth_user_updated
  AFTER UPDATE ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_user_email_confirmed();

-- ============================================================
-- LISTINGS
-- ============================================================
CREATE TABLE IF NOT EXISTS public.listings (
  id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  title text NOT NULL DEFAULT '',
  description text NOT NULL DEFAULT '',
  rent integer NOT NULL DEFAULT 0,
  deposit integer,
  utilities_included boolean NOT NULL DEFAULT false,
  unit_type text NOT NULL DEFAULT 'studio' CHECK (unit_type IN ('studio', '1br', '2br', '3br')),
  furnished boolean NOT NULL DEFAULT false,
  bedrooms integer NOT NULL DEFAULT 1,
  bathrooms numeric NOT NULL DEFAULT 1,
  start_date date NOT NULL,
  end_date date NOT NULL,
  address text NOT NULL DEFAULT '',
  lat numeric,
  lng numeric,
  gender_preference text NOT NULL DEFAULT 'any' CHECK (gender_preference IN ('any', 'female', 'male', 'nonbinary')),
  existing_roommates integer NOT NULL DEFAULT 0,
  roommate_genders text[] NOT NULL DEFAULT '{}',
  house_rules jsonb NOT NULL DEFAULT '{"pets": false, "smoking": false, "guests": true, "quiet_hours": null}',
  image_urls text[] NOT NULL DEFAULT '{}',
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_listings_user_id ON public.listings(user_id);
CREATE INDEX IF NOT EXISTS idx_listings_active ON public.listings(active);
CREATE INDEX IF NOT EXISTS idx_listings_dates ON public.listings(start_date, end_date);

-- ============================================================
-- LISTING MATCH WEIGHTS
-- ============================================================
CREATE TABLE IF NOT EXISTS public.listing_match_weights (
  listing_id uuid PRIMARY KEY REFERENCES public.listings(id) ON DELETE CASCADE,
  w_budget numeric NOT NULL DEFAULT 0.30,
  w_dates numeric NOT NULL DEFAULT 0.25,
  w_gender numeric NOT NULL DEFAULT 0.20,
  w_unit_type numeric NOT NULL DEFAULT 0.15,
  w_amenities numeric NOT NULL DEFAULT 0.10,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT weights_sum_to_one CHECK (
    ABS(w_budget + w_dates + w_gender + w_unit_type + w_amenities - 1.0) < 0.001
  )
);

-- Auto-create default weights on listing insert
CREATE OR REPLACE FUNCTION public.handle_new_listing()
RETURNS trigger AS $$
BEGIN
  INSERT INTO public.listing_match_weights (listing_id)
  VALUES (NEW.id)
  ON CONFLICT (listing_id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_listing_created ON public.listings;
CREATE TRIGGER on_listing_created
  AFTER INSERT ON public.listings
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_listing();

-- ============================================================
-- RENTER PREFERENCES
-- ============================================================
CREATE TABLE IF NOT EXISTS public.renter_preferences (
  id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id uuid NOT NULL UNIQUE REFERENCES public.profiles(id) ON DELETE CASCADE,
  rent_min integer NOT NULL DEFAULT 0,
  rent_max integer NOT NULL DEFAULT 500000,
  move_in_earliest date,
  move_in_latest date,
  move_out_earliest date,
  move_out_latest date,
  unit_type_pref text[] NOT NULL DEFAULT '{}',
  gender_env text NOT NULL DEFAULT 'no_preference' CHECK (gender_env IN ('coed', 'single', 'no_preference')),
  roommates_max integer NOT NULL DEFAULT 5,
  amenities text[] NOT NULL DEFAULT '{}',
  campus_radius_km numeric NOT NULL DEFAULT 5,
  bio text NOT NULL DEFAULT ''
);

CREATE INDEX IF NOT EXISTS idx_renter_preferences_user_id ON public.renter_preferences(user_id);

-- ============================================================
-- THREADS
-- ============================================================
CREATE TABLE IF NOT EXISTS public.threads (
  id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  lister_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  renter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  listing_id uuid REFERENCES public.listings(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(lister_id, renter_id, listing_id)
);

CREATE INDEX IF NOT EXISTS idx_threads_lister_id ON public.threads(lister_id);
CREATE INDEX IF NOT EXISTS idx_threads_renter_id ON public.threads(renter_id);

-- ============================================================
-- MESSAGES
-- ============================================================
CREATE TABLE IF NOT EXISTS public.messages (
  id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  thread_id uuid NOT NULL REFERENCES public.threads(id) ON DELETE CASCADE,
  sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  body text,
  image_url text,
  seen_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT message_has_content CHECK (body IS NOT NULL OR image_url IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS idx_messages_thread_id ON public.messages(thread_id);
CREATE INDEX IF NOT EXISTS idx_messages_created_at ON public.messages(created_at);

-- Update thread updated_at on new message
CREATE OR REPLACE FUNCTION public.handle_new_message()
RETURNS trigger AS $$
BEGIN
  UPDATE public.threads SET updated_at = now() WHERE id = NEW.thread_id;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_message_created ON public.messages;
CREATE TRIGGER on_message_created
  AFTER INSERT ON public.messages
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_message();

-- ============================================================
-- SAVES
-- ============================================================
CREATE TABLE IF NOT EXISTS public.saves (
  id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  saved_profile_id uuid REFERENCES public.profiles(id) ON DELETE CASCADE,
  saved_listing_id uuid REFERENCES public.listings(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT save_has_target CHECK (saved_profile_id IS NOT NULL OR saved_listing_id IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS idx_saves_user_id ON public.saves(user_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_saves_listing ON public.saves(user_id, saved_listing_id) WHERE saved_listing_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_saves_profile ON public.saves(user_id, saved_profile_id) WHERE saved_profile_id IS NOT NULL;

-- ============================================================
-- REPORTS
-- ============================================================
CREATE TABLE IF NOT EXISTS public.reports (
  id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  listing_id uuid NOT NULL REFERENCES public.listings(id) ON DELETE CASCADE,
  reporter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  category text NOT NULL CHECK (category IN ('inaccurate_info', 'scam', 'inappropriate_content', 'wrong_price', 'no_longer_available', 'other')),
  details text,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'reviewed', 'dismissed')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_reports_listing_id ON public.reports(listing_id);
CREATE INDEX IF NOT EXISTS idx_reports_status ON public.reports(status);

-- ============================================================
-- ROW LEVEL SECURITY
-- ============================================================

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.listings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.listing_match_weights ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.renter_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.threads ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.saves ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reports ENABLE ROW LEVEL SECURITY;

-- profiles policies
CREATE POLICY "Profiles are publicly viewable" ON public.profiles FOR SELECT USING (true);
CREATE POLICY "Users can update their own profile" ON public.profiles FOR UPDATE USING (auth.uid() = id);
CREATE POLICY "Users can insert their own profile" ON public.profiles FOR INSERT WITH CHECK (auth.uid() = id);

-- listings policies
CREATE POLICY "Active listings are publicly viewable" ON public.listings FOR SELECT USING (active = true);
CREATE POLICY "Listers can see their own inactive listings" ON public.listings FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Listers can create listings" ON public.listings FOR INSERT WITH CHECK (
  auth.uid() = user_id AND
  EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND 'lister' = ANY(role))
);
CREATE POLICY "Listers can update their own listings" ON public.listings FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "Listers can delete their own listings" ON public.listings FOR DELETE USING (auth.uid() = user_id);

-- listing_match_weights policies
CREATE POLICY "Weights are viewable by anyone" ON public.listing_match_weights FOR SELECT USING (true);
CREATE POLICY "Listing owners can update weights" ON public.listing_match_weights FOR UPDATE USING (
  EXISTS (SELECT 1 FROM public.listings WHERE id = listing_id AND user_id = auth.uid())
);
CREATE POLICY "System can insert weights" ON public.listing_match_weights FOR INSERT WITH CHECK (true);

-- renter_preferences policies
CREATE POLICY "Users can view their own preferences" ON public.renter_preferences FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Listers can view renter preferences" ON public.renter_preferences FOR SELECT USING (
  EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND 'lister' = ANY(role))
);
CREATE POLICY "Users can manage their own preferences" ON public.renter_preferences FOR ALL USING (auth.uid() = user_id);

-- threads policies
CREATE POLICY "Thread members can view threads" ON public.threads FOR SELECT USING (
  auth.uid() = lister_id OR auth.uid() = renter_id
);
CREATE POLICY "Authenticated users can create threads" ON public.threads FOR INSERT WITH CHECK (
  auth.uid() = lister_id OR auth.uid() = renter_id
);

-- messages policies
CREATE POLICY "Thread members can view messages" ON public.messages FOR SELECT USING (
  EXISTS (
    SELECT 1 FROM public.threads
    WHERE id = thread_id AND (lister_id = auth.uid() OR renter_id = auth.uid())
  )
);
CREATE POLICY "Thread members can send messages" ON public.messages FOR INSERT WITH CHECK (
  sender_id = auth.uid() AND
  EXISTS (
    SELECT 1 FROM public.threads
    WHERE id = thread_id AND (lister_id = auth.uid() OR renter_id = auth.uid())
  )
);
CREATE POLICY "Recipients can mark messages seen" ON public.messages FOR UPDATE USING (
  EXISTS (
    SELECT 1 FROM public.threads
    WHERE id = thread_id AND (lister_id = auth.uid() OR renter_id = auth.uid())
  ) AND sender_id != auth.uid()
);

-- saves policies
CREATE POLICY "Users can manage their own saves" ON public.saves FOR ALL USING (auth.uid() = user_id);

-- reports policies
CREATE POLICY "Users can create reports" ON public.reports FOR INSERT WITH CHECK (auth.uid() = reporter_id);
CREATE POLICY "Users can view their own reports" ON public.reports FOR SELECT USING (auth.uid() = reporter_id);

-- ============================================================
-- MATCHING FEED FUNCTIONS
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
    -- Score calculation
    CASE WHEN v_prefs IS NULL THEN 0.5
    ELSE (
      -- Budget match
      COALESCE(lmw.w_budget, 0.30) * CASE WHEN v_prefs.rent_max >= l.rent THEN 1.0 ELSE 0.0 END +
      -- Date overlap
      COALESCE(lmw.w_dates, 0.25) * CASE
        WHEN v_prefs.move_in_earliest IS NULL OR v_prefs.move_out_latest IS NULL THEN 0.5
        WHEN l.start_date <= v_prefs.move_in_latest AND l.end_date >= v_prefs.move_out_earliest THEN 1.0
        ELSE 0.0
      END +
      -- Gender policy match
      COALESCE(lmw.w_gender, 0.20) * CASE
        WHEN l.gender_preference = 'any' THEN 1.0
        WHEN v_prefs.gender_env = 'no_preference' THEN 0.5
        ELSE 0.5
      END +
      -- Unit type match
      COALESCE(lmw.w_unit_type, 0.15) * CASE
        WHEN array_length(v_prefs.unit_type_pref, 1) = 0 THEN 0.5
        WHEN l.unit_type = ANY(v_prefs.unit_type_pref) THEN 1.0
        ELSE 0.0
      END +
      -- Amenities match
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
LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  v_listing listings;
  v_weights listing_match_weights;
BEGIN
  SELECT * INTO v_listing FROM public.listings WHERE id = p_listing_id AND user_id = p_user_id;
  IF v_listing IS NULL THEN RETURN; END IF;

  SELECT * INTO v_weights FROM public.listing_match_weights WHERE listing_id = p_listing_id;

  RETURN QUERY
  SELECT
    rp.id, rp.user_id, rp.rent_min, rp.rent_max,
    rp.move_in_earliest, rp.move_in_latest, rp.move_out_earliest, rp.move_out_latest,
    rp.unit_type_pref, rp.gender_env, rp.roommates_max,
    rp.amenities, rp.campus_radius_km, rp.bio,
    -- Score calculation using listing's custom weights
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
