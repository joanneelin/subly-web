import { createServerClient } from '@/lib/supabase/server'
import { PROFILE_COLUMNS } from '@/lib/profiles'
import { MessagesInbox } from '@/components/messages/MessagesInbox'

export default async function RenterMessagesPage() {
  const supabase = await createServerClient()
  const { data: { user } } = await supabase.auth.getUser()

  const { data: threads } = await supabase
    .from('threads')
    .select(`*, lister:profiles!threads_lister_id_fkey(${PROFILE_COLUMNS}), renter:profiles!threads_renter_id_fkey(${PROFILE_COLUMNS}), listing:listings(id, title, rent, image_urls)`)
    .or(`lister_id.eq.${user!.id},renter_id.eq.${user!.id}`)
    .order('updated_at', { ascending: false })

  return (
    <div className="max-w-lg mx-auto h-screen">
      <MessagesInbox threads={threads ?? []} currentUserId={user!.id} basePath="/rent/messages" portal="rent" />
    </div>
  )
}
