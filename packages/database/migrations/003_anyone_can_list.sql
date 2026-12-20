-- Any authenticated user can create a listing; lister "mode" is derived from having an active listing
DROP POLICY IF EXISTS "Listers can create listings" ON public.listings;
CREATE POLICY "Authenticated users can create listings" ON public.listings
FOR INSERT WITH CHECK (auth.uid() = user_id);
