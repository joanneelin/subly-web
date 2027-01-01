import { GENDERS } from '@subletu/config'
import { Select } from '@/components/ui/Select'
import type { Gender } from '@subletu/types'

export function GenderSelect({ value, onChange }: { value: Gender | ''; onChange: (gender: Gender | '') => void }) {
  return (
    <div>
      <Select
        id="gender"
        label="Your gender (optional)"
        placeholder="Prefer not to say"
        options={GENDERS.map((g) => ({ value: g.value, label: g.label }))}
        value={value}
        onChange={(e) => onChange(e.target.value as Gender | '')}
      />
      <p className="mt-1 text-xs text-gray-500">Used to match you with places that are for women or men only. Hosts can&apos;t see it.</p>
    </div>
  )
}
