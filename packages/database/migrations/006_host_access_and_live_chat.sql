-- Lets hosts open a renter's profile, and turns on live chat updates.
-- Run in the Supabase SQL editor. Safe to re-run.

-- ============================================================
-- 1. Anyone can host since migration 003, but this rule still checked for the
--    old 'lister' role, so hosts couldn't see what a renter is looking for.
--    Being a host now means having an active listing.
-- ============================================================
DROP POLICY IF EXISTS "Listers can view renter preferences" ON public.renter_preferences;
DROP POLICY IF EXISTS "Hosts can view renter preferences" ON public.renter_preferences;
CREATE POLICY "Hosts can view renter preferences" ON public.renter_preferences
  FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.listings l WHERE l.user_id = auth.uid() AND l.active));

-- ============================================================
-- 2. Send new messages to open chats right away. People still only receive
--    messages from their own conversations.
-- ============================================================
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.messages;
  END IF;
END $$;
