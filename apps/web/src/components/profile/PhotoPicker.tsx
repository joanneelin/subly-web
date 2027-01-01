'use client'

import { useRef, useState } from 'react'
import { MAX_PHOTOS } from '@/lib/photos'

/** `file` is set for photos that haven't been uploaded yet. */
export interface ListingPhoto {
  url: string
  file?: File
}

interface PhotoPickerProps {
  photos: ListingPhoto[]
  onChange: (photos: ListingPhoto[]) => void
}

export function PhotoPicker({ photos, onChange }: PhotoPickerProps) {
  const inputRef = useRef<HTMLInputElement>(null)
  const [note, setNote] = useState<string | null>(null)

  const add = (files: File[]) => {
    const room = MAX_PHOTOS - photos.length
    setNote(files.length > room ? `You can add up to ${MAX_PHOTOS} photos, so some were left out.` : null)
    onChange([...photos, ...files.slice(0, room).map((file) => ({ url: URL.createObjectURL(file), file }))])
  }

  const remove = (photo: ListingPhoto) => {
    if (photo.file) URL.revokeObjectURL(photo.url)
    setNote(null)
    onChange(photos.filter((p) => p !== photo))
  }

  return (
    <div>
      <p className="text-sm font-medium text-gray-700">Photos</p>
      <p className="text-sm text-gray-500 mb-2">Up to {MAX_PHOTOS}. The first one is the cover.</p>

      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
        {photos.map((photo, i) => (
          <div key={photo.url}>
            <div className="relative aspect-[4/3] rounded-xl overflow-hidden bg-gray-100">
              <img src={photo.url} alt={`Photo ${i + 1}`} className="w-full h-full object-cover" />
              <button
                type="button"
                onClick={() => remove(photo)}
                aria-label={`Remove photo ${i + 1}`}
                className="absolute top-1.5 right-1.5 w-7 h-7 rounded-full bg-white/90 text-gray-700 shadow hover:bg-white"
              >
                ✕
              </button>
            </div>
            {i === 0 ? (
              <p className="mt-1 text-xs font-medium text-gray-700">Cover</p>
            ) : (
              <button
                type="button"
                onClick={() => onChange([photo, ...photos.filter((p) => p !== photo)])}
                className="mt-1 text-xs text-brand-600 hover:underline"
              >
                Make cover
              </button>
            )}
          </div>
        ))}

        {photos.length < MAX_PHOTOS && (
          <button
            type="button"
            onClick={() => inputRef.current?.click()}
            className="aspect-[4/3] rounded-xl border-2 border-dashed border-gray-300 bg-white text-sm font-medium text-gray-600 hover:border-brand-400 hover:text-brand-600 transition"
          >
            + Add photos
          </button>
        )}
      </div>

      <input
        ref={inputRef}
        type="file"
        accept="image/jpeg,image/png,image/webp"
        multiple
        hidden
        onChange={(e) => {
          add(Array.from(e.target.files ?? []))
          e.target.value = ''
        }}
      />
      {note && <p className="mt-2 text-sm text-gray-600">{note}</p>}
    </div>
  )
}
