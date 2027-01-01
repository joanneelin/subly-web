import { createServerClient } from '@/lib/supabase/server'
import { PROFILE_COLUMNS } from '@/lib/profiles'
import { SettingsView } from '@/components/profile/SettingsView'

export default async function RenterSettingsPage() {
  const supabase = await createServerClient()
  const { data: { user } } = await supabase.auth.getUser()

  const [{ data: profile }, { data: renterPrefs }, { data: own }] = await Promise.all([
    supabase.from('profiles').select(PROFILE_COLUMNS).eq('id', user!.id).single(),
    supabase.from('renter_preferences').select('*').eq('user_id', user!.id).maybeSingle(),
    supabase.from('renter_genders').select('gender').eq('user_id', user!.id).maybeSingle(),
  ])

  return <SettingsView email={user!.email ?? ''} profile={profile} renterPrefs={renterPrefs} gender={own?.gender} listings={[]} tabs={['profile', 'preferences']} />
}
