-- Signed-in users could read everyone's email address. Now no one can, except
-- through their own account. Deploy the matching app version before running this:
-- older versions select every profile column, which this refuses.
-- Run in the Supabase SQL editor. Safe to re-run.
REVOKE SELECT ON public.profiles FROM anon, authenticated;
GRANT SELECT (id, role, full_name, avatar_url, school_year, major, verified, created_at)
  ON public.profiles TO authenticated;
