import assert from 'node:assert/strict'
import { after, before, test } from 'node:test'
import { openDatabase } from './helpers.js'

let db
before(async () => { db = await openDatabase() })
after(() => db.close())

/** The score one renter sees for one listing. */
async function score(listing, renter) {
  const l = await db.listing(listing)
  return (await db.renterFeed(await db.renter(renter))).get(l.id)
}

// With no amenities chosen, amenities count half: 95 is the best score without them.
test('a listing that suits the renter in every way scores 100', async () => {
  assert.equal(await score({ furnished: true }, { amenities: ['furnished'] }), 100)
  assert.equal(await score({}, {}), 95)
})

test('rent over the budget loses 30 points', async () => {
  assert.equal(await score({ rent: 120000 }, {}), 95)
  assert.equal(await score({ rent: 120001 }, {}), 65)
})

test('dates are worth up to 25 points, by how much of the stay the lease covers', async () => {
  const june = { move_in_earliest: '2099-06-01', move_out_latest: '2099-06-30' }
  assert.equal(await score({ start_date: '2099-06-16' }, june), 82.5) // half the month
  assert.equal(await score({ start_date: '2099-07-01' }, june), 70) // none of it
  assert.equal(await score({}, { move_in_earliest: null }), 82.5) // no dates given
})

test('unit type is worth 15 points', async () => {
  assert.equal(await score({ unit_type: '2br' }, {}), 80)
  assert.equal(await score({ unit_type: '2br' }, { unit_type_pref: ['studio', '2br'] }), 95)
  assert.equal(await score({}, { unit_type_pref: [] }), 87.5)
})

test('amenities are worth 10 points, by how many the place has', async () => {
  const wants = { amenities: ['furnished', 'pet_friendly'] }
  assert.equal(await score({ furnished: true, house_rules: { pets: true } }, wants), 100)
  assert.equal(await score({ furnished: true }, wants), 95)
  assert.equal(await score({}, wants), 90)
})

test('gender is worth 20 points and depends on who is looking', async () => {
  const women = { gender_preference: 'female' }
  const men = { gender_preference: 'male' }
  assert.equal(await score(women, { gender: 'female' }), 95)
  assert.equal(await score(women, { gender: 'male' }), 75)
  assert.equal(await score(women, { gender: 'nonbinary' }), 75)
  assert.equal(await score(women, {}), 85) // not given
  assert.equal(await score(men, { gender: 'male' }), 95)
  assert.equal(await score(men, { gender: 'female' }), 75)
})

test('non-binary preferred is a preference, not a rule', async () => {
  const preferred = { gender_preference: 'nonbinary' }
  assert.equal(await score(preferred, { gender: 'nonbinary' }), 95)
  assert.equal(await score(preferred, { gender: 'female' }), 85)
})

test('wanting a co-ed or single-gender home counts too', async () => {
  assert.equal(await score({}, { gender_env: 'single' }), 85)
  assert.equal(await score({}, { gender_env: 'coed' }), 95)
  assert.equal(await score({ gender_preference: 'female' }, { gender: 'female', gender_env: 'single' }), 95)
  assert.equal(await score({ gender_preference: 'female' }, { gender: 'female', gender_env: 'coed' }), 85)
})

test('the feed is best match first, without ended or hidden listings', async () => {
  const good = await db.listing()
  const pricey = await db.listing({ rent: 999999 })
  const ended = await db.listing({ start_date: '2020-01-01', end_date: '2020-05-01' })
  const hidden = await db.listing({ active: false })
  const feed = await db.renterFeed(await db.renter())
  const order = [...feed.keys()]
  assert.ok(order.indexOf(good.id) < order.indexOf(pricey.id))
  assert.ok(!feed.has(ended.id) && !feed.has(hidden.id))
  assert.deepEqual([...feed.values()], [...feed.values()].sort((a, b) => b - a))
})

test('hosts see renters scored by the same gender rule', async () => {
  const listing = await db.listing({ gender_preference: 'female' })
  const [woman, man, unsaid] = [await db.renter({ gender: 'female' }), await db.renter({ gender: 'male' }), await db.renter()]
  const feed = await db.hostFeed(listing)
  assert.deepEqual([feed.get(woman), feed.get(man), feed.get(unsaid)], [95, 75, 85])
})

test("only the renter can read or change their gender, and no one can ask for someone else's feed", async () => {
  const renter = await db.renter({ gender: 'female' })
  const host = (await db.listing()).user_id
  const read = (who) => db.as(who, 'SELECT gender FROM renter_genders WHERE user_id = $1', [renter])
  assert.deepEqual(await read(renter), [{ gender: 'female' }])
  assert.deepEqual(await read(host), [])
  await assert.rejects(read(null), /permission denied/)
  assert.deepEqual(await db.as(host, "UPDATE renter_genders SET gender = 'male' WHERE user_id = $1 RETURNING 1", [renter]), [])
  await assert.rejects(db.as(host, "INSERT INTO renter_genders VALUES ($1, 'male')", [await db.person()]), /row-level security/)
  await assert.rejects(db.as(host, 'SELECT * FROM get_renter_feed($1)', [renter]), /not allowed/)
  await assert.rejects(db.as(null, 'SELECT * FROM get_renter_feed($1)', [renter]), /permission denied/)
})
