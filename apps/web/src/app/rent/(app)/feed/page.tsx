import { createServerClient } from '@/lib/supabase/server'
import { PROFILE_COLUMNS } from '@/lib/profiles'
import { FeedView } from '@/components/feed/FeedView'

export default async function RenterFeedPage() {
  const supabase = await createServerClient()
  const { data: { user } } = await supabase.auth.getUser()

  if (!user) return <FeedView profile={null} isLister={false} isGuest />

  const [{ data: profile }, { data: prefs }] = await Promise.all([
    supabase.from('profiles').select(PROFILE_COLUMNS).eq('id', user.id).single(),
    supabase.from('renter_preferences').select('id').eq('user_id', user.id).maybeSingle(),
  ])

  return <FeedView profile={profile} isLister={false} hasPreferences={!!prefs} />
}
