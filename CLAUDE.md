# Working on Rattatee

Rattatee has no server of its own. It saves rides, searches places and asks
for routes through tallinntastebuds.ee, and that site's `CLAUDE.md`
(`etibarhasanov/tallinntastebuds`) is the authority on what its routes answer
— **What the app reads** there has a section for this app listing every route,
field and error word it depends on. A route this app starts reading is added
there the same week, and an error word it has no sentence for is decided
there first.

## Branches: develop is where the work goes, main is what was released

- **`develop` is where all ordinary work lands.** Branch from it, open pull
  requests into it, rebase onto it. A session's own branch is cut from
  `develop`, never from `main`.
- **`main` is the default branch and holds only releases.** Nothing is
  committed to it directly and no feature branch is merged into it. When the
  owner says a version is ready and names its number, `develop` is merged
  into `main`, `MARKETING_VERSION` in `Rattatee.xcodeproj/project.pbxproj`
  is that number, and the merge is tagged `v<number>` — which packages it and
  sends it to TestFlight (`docs/RELEASING.md`). The version number is the
  owner's to choose; a session does not pick one.
- **0.6.9** was the first release made this way, on 2026-11-20.

## Every request has a price

The site runs on Cloudflare's free plan. Its database bills every row a
request reads, and past five million rows in a UTC day every read on the
account fails until midnight — for the website, the map app and every copy of
this one at once. On 2026-11-18 the website alone did that before noon.

An app multiplies whatever it does by every phone it is on, so a request is
designed with its frequency in mind before it is written:

1. **Say how often it runs.** Per ride, per foreground, per network change,
   per keystroke, per minute while riding — and multiply by a thousand
   riders.
2. **Nothing retries without a wait that grows.** A waiting ride that
   fails is put off by `Store.retryWait`, a minute doubling to six hours —
   A RIDE THAT FAILS WAITS LONGER EACH TIME in `Core/Store.swift`.
   The app coming to the front and the network coming back happen many times
   a day; before that wait, each sent every waiting ride again. Save, Try now
   and signing in are a person asking and go past it, never past `often`.
3. **A refusal sending again cannot change is final.** `short`, `fast` and
   `malformed` today, and `signed-out` for a ride with nothing inside the
   four cities, which goes without `anon` (`Store.send`). A new one is added
   to that list and to the site's section together, or an installed app
   sends that ride for ever — slowly now, but for ever.
4. **Typing is debounced and has a floor**: 300 ms and three letters, as
   Where to? is.
5. **Keep what does not change.** The places roll is kept a week in
   `venues.json`, and a failed fetch of it waits `Store.retryWait` like
   everything else.
6. **Rerouting is asked when the rider has plainly left the way, and is
   bounded by time.** Riding, a new way is asked for at once from a rider
   riding away from the old one where it turns — `leaving`, `Way.turns` —
   or 150 m off it, and after twenty seconds ridden off it that were not
   beside it going the same way — `lostSeconds`, `beside` — and never
   sooner than thirty seconds after the last was asked, answered or not —
   `rerouteEvery`, all in `Core/Store.swift`. A street beside the way asks
   nothing, the last 300 m to the place ask nothing, and each new way the
   rider does not ride doubles the wait for the next, to four minutes —
   `wait`, FEWER NEW WAYS, AND FEWER WORDS there, from 2026-12-04. So a
   rider who never rides the way they are given asks seventeen times a
   ridden hour, where it was 120, which is still the ceiling nothing
   passes; and *New way* on the row is one request a press, by a person.
   WHAT IT ASKS, IN REQUESTS A RIDDEN HOUR there is the sum. On a train or
   in a car — the phone measuring itself past 40 km/h, `carriedSpeed` —
   nothing is asked, and riding again one new way is. Until 2026-11-24 the
   time held only after a miss, and a slow train whose points were kept as
   riding asked every 150 m it went. A new rule that asks more often says
   how often, in requests per ridden hour.
7. **A setting is sent, not asked.** Ways by bike under Account
   (`Core/WayRules.swift`) adds `avoid` to the way requests the app already
   makes, and asks the way on the card again once when Account is left with
   a switch changed — one request a visit, not one a switch. A rider off the
   defaults is a different address, so their first ask of a trip is not
   answered from the website's cache.

**A query run by hand is priced too.** The Cloudflare tool a session holds
reaches the site's production database from here as well, so
`.claude/hooks/d1-gate.mjs` runs the site's own gate on every door into
D1 a session has — `d1_database_query`, any MCP tool that names D1 or
Cloudflare, and `wrangler d1` or curl to D1's API in the shell: a write
asks, a read past 2,000 rows asks, and a restore or a deleted database is
refused. It needs the site checked out beside this one
(`../tallinntastebuds`); without it, every call that looks like D1 asks.

The site's side of the same rule is **Every read has a price, set before it
is written** in its `CLAUDE.md`. A change here that made the site dearer
shows up on Cloudflare's dashboard and nowhere else — D1, the database,
Metrics, and its list of statements by rows read — which the owner can open
and a session cannot.
