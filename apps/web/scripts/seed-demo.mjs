// Seeds demo listings so visitors see something in the feed.
// Run from apps/web:  node --env-file=.env.local scripts/seed-demo.mjs
// Safe to re-run: reuses the demo users and replaces their listings.
import { createClient } from '@supabase/supabase-js'

const url = process.env.NEXT_PUBLIC_SUPABASE_URL
const key = process.env.SUPABASE_SERVICE_ROLE_KEY
if (!url || !key) throw new Error('Missing NEXT_PUBLIC_SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY')

const supabase = createClient(url, key, { auth: { persistSession: false } })

const DEMO = [
  {
    email: 'demo-chestnut@example.com',
    full_name: 'Maya Chen',
    school_year: 'Junior',
    major: 'Economics',
    listing: {
      title: 'Furnished studio at Chestnut Hall',
      description:
        'Bright studio in Chestnut Hall, a few minutes walk to campus. Fully furnished with a queen bed, desk and kitchenette. Laundry and gym in the building. Subletting while I study abroad.',
      rent: 145000,
      deposit: 50000,
      utilities_included: true,
      unit_type: 'studio',
      furnished: true,
      bedrooms: 1,
      bathrooms: 1,
      start_date: '2027-01-10',
      end_date: '2027-05-15',
      address: 'Chestnut Hall, Chestnut St, Philadelphia, PA',
      gender_preference: 'any',
      existing_roommates: 0,
      roommate_genders: [],
      house_rules: { pets: false, smoking: false, guests: true, quiet_hours: '11pm-7am' },
    },
  },
  {
    email: 'demo-mark@example.com',
    full_name: 'Jordan Patel',
    school_year: 'Senior',
    major: 'Computer Science',
    listing: {
      title: 'Private room in a 2BR at The Mark',
      description:
        'Your own bedroom and bathroom in a modern 2BR at The Mark. Rooftop lounge, study rooms and in-unit laundry. One friendly roommate who is usually at the library.',
      rent: 130000,
      deposit: 40000,
      utilities_included: false,
      unit_type: '2br',
      furnished: true,
      bedrooms: 2,
      bathrooms: 2,
      start_date: '2027-05-20',
      end_date: '2027-08-15',
      address: 'The Mark, University City, Philadelphia, PA',
      gender_preference: 'any',
      existing_roommates: 1,
      roommate_genders: ['male'],
      house_rules: { pets: false, smoking: false, guests: true, quiet_hours: null },
    },
  },
  {
    email: 'demo-standard@example.com',
    full_name: 'Sofia Ramirez',
    school_year: 'Sophomore',
    major: 'Nursing',
    listing: {
      title: 'Room in a 3BR at The Standard',
      description:
        'Spacious bedroom in a 3BR at The Standard with a private bath. Pool, fitness center and shuttle to campus. Two roommates who are clean and easygoing. Pets OK!',
      rent: 115000,
      deposit: 30000,
      utilities_included: true,
      unit_type: '3br',
      furnished: true,
      bedrooms: 3,
      bathrooms: 3,
      start_date: '2027-06-01',
      end_date: '2027-08-20',
      address: 'The Standard, Philadelphia, PA',
      gender_preference: 'female',
      existing_roommates: 2,
      roommate_genders: ['female', 'female'],
      house_rules: { pets: true, smoking: false, guests: true, quiet_hours: '12am-8am' },
    },
  },
]

async function findOrCreateUser(email) {
  const { data, error } = await supabase.auth.admin.createUser({ email, email_confirm: true })
  if (!error) return data.user.id
  // Already exists: find it.
  for (let page = 1; ; page++) {
    const { data: list, error: listErr } = await supabase.auth.admin.listUsers({ page, perPage: 1000 })
    if (listErr) throw listErr
    const u = list.users.find((x) => x.email === email)
    if (u) return u.id
    if (list.users.length < 1000) throw error
  }
}

for (const d of DEMO) {
  const id = await findOrCreateUser(d.email)

  const { error: pErr } = await supabase.from('profiles').upsert({
    id,
    role: ['lister'],
    full_name: d.full_name,
    school_email: d.email,
    school_year: d.school_year,
    major: d.major,
    verified: true,
  })
  if (pErr) throw pErr

  const { error: delErr } = await supabase.from('listings').delete().eq('user_id', id)
  if (delErr) throw delErr

  const { data: l, error: lErr } = await supabase
    .from('listings')
    .insert({ ...d.listing, user_id: id, active: true })
    .select('id, title')
    .single()
  if (lErr) throw lErr
  console.log(`✓ ${d.full_name}: ${l.title} (${l.id})`)
}
