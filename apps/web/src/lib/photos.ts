import type { SupabaseClient } from '@supabase/supabase-js'

export const MAX_PHOTOS = 8
const BUCKET = 'listing-photos'
const MAX_SIDE = 1600

/** Shrinks a photo and saves it as a new JPEG, which also drops hidden details such as GPS location. */
async function shrinkPhoto(file: File): Promise<Blob> {
  let bitmap: ImageBitmap
  try {
    bitmap = await createImageBitmap(file)
  } catch {
    throw new Error(`Couldn't open ${file.name}. Try a JPG or PNG.`)
  }
  const scale = Math.min(1, MAX_SIDE / Math.max(bitmap.width, bitmap.height))
  const canvas = document.createElement('canvas')
  canvas.width = Math.max(1, Math.round(bitmap.width * scale))
  canvas.height = Math.max(1, Math.round(bitmap.height * scale))
  const ctx = canvas.getContext('2d')!
  ctx.fillStyle = '#fff' // transparent PNGs would turn black
  ctx.fillRect(0, 0, canvas.width, canvas.height)
  ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height)
  bitmap.close()
  const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.85))
  if (!blob) throw new Error(`Couldn't open ${file.name}. Try a JPG or PNG.`)
  return blob
}

export async function uploadPhoto(supabase: SupabaseClient, userId: string, file: File): Promise<string> {
  const blob = await shrinkPhoto(file)
  const path = `${userId}/${crypto.randomUUID()}.jpg`
  const { error } = await supabase.storage.from(BUCKET).upload(path, blob, { contentType: 'image/jpeg' })
  if (error) throw new Error(`Couldn't upload ${file.name}. Please try again.`)
  return supabase.storage.from(BUCKET).getPublicUrl(path).data.publicUrl
}

/** Deletes photos this host uploaded. Other addresses, such as the demo photos, are left alone. */
export async function deletePhotos(supabase: SupabaseClient, userId: string, urls: string[]) {
  const marker = `/${BUCKET}/${userId}/`
  const paths = urls.filter((u) => u.includes(marker)).map((u) => `${userId}/${u.split(marker)[1]}`)
  if (paths.length > 0) await supabase.storage.from(BUCKET).remove(paths)
}
