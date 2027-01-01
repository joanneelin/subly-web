import { createServerClient } from '@/lib/supabase/server'
import { PROFILE_COLUMNS } from '@/lib/profiles'
import { SettingsView } from '@/components/profile/SettingsView'

export default async function HostSettingsPage() {
  const supabase = await createServerClient()
  const { data: { user } } = await supabase.auth.getUser()

  const { data: profile } = await supabase.from('profiles').select(PROFILE_COLUMNS).eq('id', user!.id).single()

  return <SettingsView email={user!.email ?? ''} profile={profile} renterPrefs={null} listings={[]} tabs={['profile']} />
}
