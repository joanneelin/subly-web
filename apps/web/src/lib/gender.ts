import type { SupabaseClient } from '@supabase/supabase-js'
import type { Gender } from '@subletu/types'

/** Saves a renter's gender, or removes it when they'd rather not say. Only they can read it back. */
export async function saveGender(supabase: SupabaseClient, userId: string, gender: Gender | '') {
  const table = supabase.from('renter_genders')
  const { error } = gender
    ? await table.upsert({ user_id: userId, gender })
    : await table.delete().eq('user_id', userId)
  return error
}
