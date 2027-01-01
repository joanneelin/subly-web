// Runs the real migrations in an in-memory Postgres, so the tests score with the same SQL as the site.
import { readFileSync, readdirSync } from 'node:fs'
import { PGlite } from '@electric-sql/pglite'
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto'
import { uuid_ossp } from '@electric-sql/pglite/contrib/uuid_ossp'

const MIGRATIONS = new URL('../migrations/', import.meta.url)

/** The parts of Supabase the migrations expect to find. */
const SUPABASE = `
  CREATE ROLE anon;
  CREATE ROLE authenticated;
  CREATE SCHEMA auth;
  CREATE TABLE auth.users (id uuid PRIMARY KEY, email text, email_confirmed_at timestamptz);
  CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
    $$ SELECT nullif(current_setting('test.uid', true), '')::uuid $$;
  CREATE SCHEMA storage;
  CREATE TABLE storage.buckets (id text PRIMARY KEY, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
  CREATE TABLE storage.objects (id uuid, bucket_id text, name text);
  CREATE FUNCTION storage.foldername(name text) RETURNS text[] LANGUAGE sql AS $$ SELECT string_to_array(name, '/') $$;
  CREATE PUBLICATION supabase_realtime;
  GRANT USAGE ON SCHEMA public, auth, storage TO anon, authenticated;
  ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO anon, authenticated;
`

export async function openDatabase() {
  const db = new PGlite({ extensions: { uuid_ossp, pgcrypto } })
  await db.exec(SUPABASE)
  for (const file of readdirSync(MIGRATIONS).sort()) {
    await db.exec(readFileSync(new URL(file, MIGRATIONS), 'utf8'))
  }

  let people = 0
  const insert = async (table, row) => {
    const keys = Object.keys(row)
    const { rows } = await db.query(
      `INSERT INTO public.${table} (${keys}) VALUES (${keys.map((_, i) => `$${i + 1}`)}) RETURNING *`,
      Object.values(row),
    )
    return rows[0]
  }

  /** Runs a query the way the site does: as a signed-in person, or as a guest when userId is null. */
  const as = async (userId, sql, params) => {
    await db.exec(`SET test.uid = '${userId ?? ''}'; SET ROLE ${userId ? 'authenticated' : 'anon'}`)
    try {
      return (await db.query(sql, params)).rows
    } finally {
      await db.exec('RESET ROLE')
    }
  }

  const person = async () => {
    const id = `00000000-0000-4000-8000-${String(++people).padStart(12, '0')}`
    await db.query('INSERT INTO auth.users VALUES ($1, $2, now())', [id, `person${people}@example.com`])
    return id
  }

  return {
    as,
    person,
    close: () => db.close(),
    /** A $1,000 studio for June to August 2099, open to anyone, unless told otherwise. */
    listing: async (row = {}) =>
      insert('listings', {
        user_id: row.user_id ?? (await person()), rent: 100000, unit_type: 'studio',
        start_date: '2099-06-01', end_date: '2099-08-31', ...row,
      }),
    /** A renter that listing suits perfectly, unless told otherwise. */
    renter: async ({ gender, ...prefs } = {}) => {
      const id = await person()
      await insert('renter_preferences', {
        user_id: id, rent_max: 120000, unit_type_pref: ['studio'],
        move_in_earliest: '2099-06-01', move_out_latest: '2099-08-31', ...prefs,
      })
      if (gender) await insert('renter_genders', { user_id: id, gender })
      return id
    },
    /** Match percentage by listing id, in the order the renter sees them. */
    renterFeed: async (renter) => {
      const rows = await as(renter, 'SELECT id, match_score FROM get_renter_feed($1, 100)', [renter])
      return new Map(rows.map((r) => [r.id, Math.round(r.match_score * 1000) / 10]))
    },
    /** Match percentage by renter id, in the order the host sees them. */
    hostFeed: async (listing) => {
      const rows = await as(listing.user_id, 'SELECT user_id, match_score FROM get_lister_feed($1, $2, 100)', [listing.user_id, listing.id])
      return new Map(rows.map((r) => [r.user_id, Math.round(r.match_score * 1000) / 10]))
    },
  }
}
