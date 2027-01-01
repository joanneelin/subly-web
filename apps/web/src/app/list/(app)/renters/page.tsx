import { createServerClient } from '@/lib/supabase/server'
import { PROFILE_COLUMNS } from '@/lib/profiles'
import { FeedView } from '@/components/feed/FeedView'

export default async function HostRentersPage() {
  const supabase = await createServerClient()
  const { data: { user } } = await supabase.auth.getUser()

  const { data: profile } = await supabase.from('profiles').select(PROFILE_COLUMNS).eq('id', user!.id).single()

  return <FeedView profile={profile} isLister={true} fixedTab="lister" />
}
