# Subly

**Campus subletting, made simple.** Students going abroad or leaving for an internship need someone to take over their lease, and other students need a place for just those months. Subly puts both in one place: hosts post their sublet, and renters see places ranked by how well they fit.

**Live site:** https://subly-web-web.vercel.app (you can browse without an account)

![Browsing sublets without an account](docs/browse.png)

![A listing page](docs/listing.png)

## What you can do

**Without an account**
- Browse listings and filter them by price, unit type and gender policy
- Open a listing to see photos, rent, lease dates, roommates and house rules

**As a renter**
- Set your budget, dates, unit type and must-haves, and see a match score on every listing
- Save listings, message hosts and report a listing that looks wrong

**As a host**
- Post sublets with photos, and edit or hide them any time
- See renters ranked by how well they fit your place, and message them

One account can do both, and you can switch between renting and hosting from the menu.

## How matching works

Each listing gets a score from 0 to 100%, worked out in the database (`get_renter_feed`):

| What's compared | Weight |
|---|---|
| Rent is within the renter's budget | 30% |
| How much of the renter's stay the lease covers | 25% |
| The listing's gender rule suits the renter | 20% |
| Unit type | 15% |
| Furnished and pet friendly, if the renter asked for them | 10% |

Renters can give their gender so places for women or men only are scored properly. It's optional, and hosts can't see it.

The best matches come first, and sublets that have ended are hidden. Hosts get a similar ranking of renters (`get_lister_feed`).

## Built with

Next.js, TypeScript and Tailwind CSS for the site, Supabase for the database, sign-in and live messages, and Vercel for hosting. It's a Turborepo monorepo:

```
apps/web             the website
packages/database    SQL for the tables, security rules and matching
packages/types       shared TypeScript types
packages/config      shared options, such as unit types and report reasons
```

## Run it yourself

You need Node 20 or newer and a [Supabase](https://supabase.com) project.

1. In Supabase's SQL editor, run the files in `packages/database/migrations` in order.
2. Install, and create your settings file:
   ```bash
   npm install
   cp apps/web/.env.local.example apps/web/.env.local
   ```
3. Fill in the three Supabase values in `apps/web/.env.local`. Keep the service role key private. Only the demo script uses it.
4. Optional: add the three demo listings.
   ```bash
   cd apps/web && node --env-file=.env.local scripts/seed-demo.mjs
   ```
5. From the main folder, run `npm run dev` and open http://localhost:3000.

`npm test` runs the migrations in an in-memory Postgres and checks the match scores.
