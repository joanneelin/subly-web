import { notFound } from 'next/navigation'
import { createServerClient } from '@/lib/supabase/server'
import { PROFILE_COLUMNS } from '@/lib/profiles'
import { RenterProfileView } from '@/components/profile/RenterProfileView'

export default async function HostProfilePage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params
  const supabase = await createServerClient()
  const { data: { user } } = await supabase.auth.getUser()

  const { data: profile } = await supabase.from('profiles').select(PROFILE_COLUMNS).eq('id', id).single()
  if (!profile) notFound()

  const { data: renterPrefs } = await supabase
    .from('renter_preferences').select('*').eq('user_id', id).maybeSingle()

  return (
    <RenterProfileView
      profile={profile}
      renterPrefs={renterPrefs}
      currentUserId={user?.id}
      isOwnProfile={user?.id === id}
    />
  )
}
