# Analytics

What is recorded when somebody finishes a Rosary, where it comes from, and
what the iOS and Android apps send; and the two other things that are
counted, the apps' other devotions ("Devotion tallies") and the website's
page views ("Page views").

**The rule for all of it: count prayers, never people.** There is no
account, device, install or session identifier, rotated or otherwise, no
analytics cookie of ours, and no full network address stored. The apps run
nobody else's analytics code. The website carries three tags of other
companies beside these counts, two of them only with the visitor's consent:
see "Analytics tags" in `docs/PUBLIC_SITE.md`. None of them touches what is
described here.

Nothing here prompts anyone for anything. There is no location permission
dialog, no Core Location, and no tracking prompt, on any surface.

| What | Table | One row is | Written by |
| --- | --- | --- | --- |
| A finished Rosary | `rosary_completions` | one Rosary | the apps and the prayer page, on Complete |
| Another devotion | `devotion_tallies` | a day's count | the apps, `POST /api/v2/events` |
| A website page opened | `page_view_tallies` | a day's count | the website itself |

---

## What a completion row holds

| Column | Source | Example |
| --- | --- | --- |
| `completed_at` | The server's clock | `2026-08-22T19:11:00Z` |
| `form` | Reported by the client; `meditation_set` when it says nothing | `"scriptural"` |
| `meditation_set_id` | Reported by the client; null for a Rosary prayed without a set | `42` |
| `category` | Reported by the client, for a Rosary without a set; null with one, whose own category says it | `"joyful"` |
| `app_version` | Reported by the app; null when it does not say | `"4.3"` |
| `source` | The surface it was prayed on | `"web"`, `"ios"`, `"android"`, `"other"` |
| `city`, `region`, `country`, `country_code` | Looked up from `ip_prefix` by a background job | `"Dallas"`, `"Texas"`, `"United States"`, `"US"` |
| `ip_prefix` | The request's address, truncated | `"203.0.113.0"` |
| `time_zone`, `locale` | Reported by a client that sends them; no build of the app does | `"America/Chicago"`, `"en-US"` |
| `prayed_aloud` | Reported by the client: was the spoken Rosary on | `true`, `false`, or `nil` when not reported |

The full IP address is never stored, and never sent to the geolocation
provider. It exists in memory long enough to key the rate limit, and what
is written down is the IPv4 `/24` or the IPv6 `/48`. The place is looked up
afterwards by an Oban job (the completion's `:locate` trigger), whose only
argument is the completion's id; the job reads the stored prefix and asks
the provider about that. Providers keep their data by network block, and
`ipapi.co` reports a /24 as its own record (`"network": "8.8.8.0/24"` for
both `8.8.8.0` and `8.8.8.8`), so the prefix places a completion exactly as
well as the full address would. The job survives a restart, and its
history is at `/admin/jobs`.

A lookup that cannot be made (a timeout, a 429, a 5xx) is retried, three
attempts in all, and then discarded. So the trigger also sweeps, at 23
minutes past every hour (`Completion.LocateScheduler`): it reads the
completions from the **last two days** that have a prefix and no country,
newest first, **at most 25** of them, and queues the lookup for each one
that has none waiting. A completion placed in the meantime drops out of
the read, and one older than two days is never asked about again, so a
provider that answers it cannot place an address is not asked about it
forever. With geolocation off the read is empty and nothing is queued
(`Completion.OnlyWhenLocating`). What is sent is unchanged: the stored
prefix, to the same provider; only the moment can be later.

Nothing on the row links it to any other row. There is no account, device or
install identifier, rotated or otherwise, so two Rosaries prayed on the same
phone cannot be told apart from two prayed by strangers.

### The forms of the Rosary

`LumenViae.Rosary.CompletionForms` is the list:

| `form` | The Rosary prayed |
| --- | --- |
| `meditation_set` | With a meditation set. The default, so a client that names only a set is counted as it always was. A set is required, except for one built into an app (below). |
| `scriptural` | The Scriptural Rosary: a verse before each Hail Mary |
| `no_meditation` | The prayers alone: the apps' Audio Rosary, the website's holy form |
| `seven_sorrows` | The Seven Sorrows chaplet prayed without a set. Its category is always `seven_sorrows`. |
| `guided` | The first, guided Rosary |

**A set built into an app.** The apps carry a few sets of their own for when
there is no connection, under negative ids this server does not know. Such a
Rosary is sent as `form: "meditation_set"` with its `category` and no
`meditation_set_id`, and is recorded with a null set: `/admin/analytics`
counts it under Meditation set, and the Completions list calls it "Set built
into the app". Both must be said. A request with no form, or with no
category, has left its set out and is still refused, and a negative id is
refused like any other id with no set, so one is never stored. The built-in
Seven Sorrows set is sent as `seven_sorrows`.

Every form but the first may leave the set out, and then says which
mysteries with `category` (a slug of `LumenViae.Rosary.Categories`), which
is optional. `app_version` is a string of up to three short dot-separated
numbers (`LumenViae.Rosary.AppVersion`), the store version without the build
number; any other text is recorded as no version rather than failing the
completion. Send a string: v2 and GraphQL refuse a JSON number. An app must
never put anything in it but the version it ships with, the same for every
install.

**Rolling back past this.** A release from before December 2026 cannot show a
completion without a set: its dashboard and Completions screen crash while
one is in the list, though the public site and the APIs are unaffected. The
migration's `down` is refused by Postgres while such rows exist. Fix
forward, or first delete the rows where `meditation_set_id` is null.

---

## The iOS app

`POST /api/completions` takes the set and, since 4.0, whether the spoken
Rosary was on. That is the whole of what any build sends today (see
docs/IOS_API_CONTRACT.md, section 6):

```jsonc
POST /api/completions
Content-Type: application/json

{
  "meditation_set_id": 42,
  "prayed_aloud": true              // 4.0 and later; a JSON boolean
}
```

Builds 1.0 to 3.0 send `meditation_set_id` alone and behave exactly as they
always did.

### What the next build may add

`form`, `category` and `app_version`, all optional, and with them the
Rosaries prayed without a set:

```jsonc
{"meditation_set_id": 42, "prayed_aloud": true, "app_version": "4.3"}

{"form": "scriptural", "category": "joyful", "prayed_aloud": false, "app_version": "4.3"}
```

v1 never fails a completion over one of the three: a `form` or `category`
it does not know is dropped. With no set and no form that can do without
one, it answers the `400 invalid_argument` it always has.

### Two fields the server accepts and no build sends

`time_zone` and `locale` are optional fields of the same body. No build of
the app has ever sent them, so every row the app has written has both as
null, and a timezone is still the better signal of habit (praying at six
in the morning) than a datacentre geolocation is of place. If a build ever
does send them, nothing on the server has to change:

```jsonc
{
  "meditation_set_id": 42,
  "prayed_aloud": true,
  "time_zone": "America/Chicago",   // optional; an IANA name, stored as given
  "locale": "en-US"                 // optional; stored as given, at most 32 characters
}
```

On iOS both would come from settings the person chose
(`TimeZone.current.identifier`, `Locale.current.identifier`): no usage
description in `Info.plist`, no prompt, not Core Location. The server
stores each string as given, bounds its length, and drops a value of the
wrong type rather than failing the completion over it.

The GraphQL mutation `recordCompletion` is the same write with the same
inputs, `time_zone` and `locale` excepted; see docs/GRAPHQL.md.

### What the response looks like

Unchanged for a completion with a set: still `201` with the three keys the
app already decodes. A Rosary without a set answers the same three keys
with `meditation_set_id` null, so a build that sends one must decode that
key as optional:

```json
{ "data": { "id": 1, "meditation_set_id": 42, "completed_at": "2026-08-22T19:11:00Z" } }
```

### Two responses worth handling

| Status | `error.code` | Meaning |
| --- | --- | --- |
| `403` | `automated_client` | The request's user agent looks like a crawler |
| `429` | `rate_limited` | Too many completions from this address this hour (20, counted per machine, and production runs two). Carries a `Retry-After` header, in whole seconds, until the hour ends |

Neither should happen to a real person using the app. If either starts
appearing, something is wrong with the request rather than with the person:
a `403` means the app's `User-Agent` has been set to something that reads as
a bot, and a `429` means many devices are sharing one address — a parish on
one connection, or a carrier-grade NAT. "One address" is the whole address
for IPv4 and the **/64** for IPv6: a phone or a home connection is handed a
whole /64 and, with privacy extensions, changes its address inside it as it
likes, so counting the full address gave such a caller a fresh budget on
every request. Two devices in one /64, a campus say, share a budget.

Failing quietly is the right behaviour for both. A completion that was not
recorded is a missing analytics row, not a missing Rosary, and it is not
worth an error in front of somebody who has just finished praying.

The `429` is the completion action's own rate limit, not something this route
adds: the website, this route, `POST /api/v2/completions` and GraphQL's
`recordCompletion` all record a completion through the same `Completion`
actions, so all four spend one budget per address and a client does not double its allowance by using more
than one. The status, the code and the body are unchanged from when the
limit stood in front of the route; the `Retry-After` header is added and is
not read by any build. See "Rate limits" in
[ARCHITECTURE.md](ARCHITECTURE.md).

---

## The Android app

The Android app calls `/api/v2` and nothing else, so it records a
completion with `POST /api/v2/completions`, the same two attributes the
iOS app sends, and may add the same three (docs/JSON_API.md, "Recording a
completion"):

```jsonc
POST /api/v2/completions
Content-Type: application/vnd.api+json

{"data": {"type": "completion", "attributes": {"meditation_set_id": 42, "prayed_aloud": true}}}
```

Nothing in the body says which app it is. The app identifies itself by
its user agent,

```
LumenViae-Android/<versionName> (Android <release>; <model>)
```

for example `LumenViae-Android/1.0.0 (Android 14; Pixel 8)`, and the
server reads the surface from that (`LumenViae.Rosary.Completion.AppSource`):
an agent containing `Android`, in any case, is recorded as `"android"`; the
iOS app's agent, `<name>/<build> CFNetwork/<version> Darwin/<version>`
(`app/5 CFNetwork/3826.500.111 Darwin/25.0.0`), as `"ios"`; and anything
else, a missing agent included, as `"other"`, so a script or an unknown
client is not counted as an iPhone. v1's `POST /api/completions` still
records `"ios"`: only the iOS app calls it.

**The app must set that agent, and never send its HTTP library's
default.** OkHttp, which Retrofit, Coil and most Android HTTP stacks use,
sends `okhttp/<version>`, and `okhttp` is on `LumenViae.BotDetection`'s list
because scripts use it: left at the default, every completion would answer
`403 automated_client`, which a client drops without retrying, and
Android's figures would read zero with nothing saying why. Android's stock
`Dalvik/2.1.0 (Linux; U; Android 14; ...)` would pass and be recorded as
Android, but is not what the app sends. The tests in
`test/lumen_viae_web/bot_detection_test.exs` and the two completion
suites pin all three.

The two responses worth handling, and the reason to fail quietly on both,
are the iOS app's above.

---

## The website

Nothing to do. `LumenViaeWeb.Plugs.PutClientIP` reads the header Caddy writes (`X-Real-IP`) during
the HTTP request and puts it in the session; the prayer LiveView reads it
from there, reads the user agent from the socket, and records
`source: "web"` when Complete is pressed, with `prayed_aloud` set from the
page's "Pray aloud" switch. A Rosary prayed from a category without a set
(`/mysteries/:category/pray`) is recorded with its category and its form:
`scriptural`, or `no_meditation` for the prayers alone, or `seven_sorrows`
for the chaplet. The page is rate limited like every other way in,
by the action; a refused completion is simply not written, and the reader is
sent on as usual.

The address cannot be taken from the socket directly - `connect_info` only
carries headers beginning with `x-`, so it cannot be relied on to carry the
proxy's header, and `X-Forwarded-For` cannot be read without knowing the proxy layout. An
earlier version guessed at that and attributed every website Rosary to the old
host's proxy in Chicago.

---

## Devotion tallies

`LumenViae.Rosary.DevotionTally` counts the apps' other devotions: one
row per (day, event, surface, app version), and a number that goes up.
There is no row per use, so there is no time of day, no place, no address
and nothing that ties one use to another.

```jsonc
POST /api/v2/events
Content-Type: application/vnd.api+json

{"data": {"type": "event", "attributes": {"event": "chant_played", "app_version": "4.3"}}}
```

answers `201`. The events are `LumenViae.Rosary.DevotionEvents`:

| `event` | Send it once when |
| --- | --- |
| `prayer_book_prayer_prayed` | a prayer of the Prayer Book is prayed |
| `prayer_book_order_prayed` | an order of prayer is finished |
| `novena_day_prayed` | a day of a novena is prayed |
| `consecration_day_completed` | a day of the Consecration is completed |
| `chant_played` | a chant is played |
| `missal_day_opened` | a day's Mass is opened |
| `office_hour_opened` | an hour of the Office is opened |
| `reading_chapter_finished` | a chapter of a book is finished |

An event says that, never which prayer, chant or chapter. A name not on the
list is `422 unknown_event`; a new one is a line in the module, a line
here, and a look at the privacy policy. The day is Central time's, the
surface comes from the user agent exactly as a completion's does, and the
app must send its own user agent for the same reason: a scripted one
answers `403 automated_client`. The limit is 120 an hour per address, its
own budget, kept in memory only and per machine; over it, `429 rate_limited` with
`Retry-After`. Drop both, never queue or retry. After 40 versions of one
event on one surface in a day, a new one is counted under no version, so
made-up versions cannot fill the table.

The website sends none: its pages are counted below.

---

## Page views

`LumenViae.Rosary.PageViewTally` counts the website's pages: one row per
(day, page, referring site, `utm_source`, `utm_medium`, `utm_campaign`).
It is first-party and server-side: no script, no cookie, nothing read from
or written to the browser, and no address stored.

What is a view, decided by `LumenViaeWeb.PageViews`:

- a full load of a public page: a `GET` answered `200` with HTML, counted
  by a plug in the `:browser` pipeline once the page has been answered;
- a page reached by a link inside the site, which LiveView opens over its
  socket with no request: counted by the public live session's hook, on
  the page's first mount only.

Not a view: a socket connecting after a full load, or reconnecting; a move
within a page (the next bead); a crawler; a test (below); `HEAD`; a browser fetching ahead;
the console, the APIs and files. An address past 300 views in an hour is
served as ever and not counted.

What is kept of one:

| Column | Holds |
| --- | --- |
| `path` | the route's template, `/mysteries/:category/pray`, never the address asked for |
| `referrer_host` | the host alone, `reddit.com`; empty for none, for this site, and for a bare network address |
| `utm_*` | the link's campaign tags, lower case, at most 64 letters, digits, spaces, dots, dashes and underscores and at most 8 digits; anything else is dropped, an email address or a per-reader id (a UUID, a hash) included |

`PageViewTally.Buffer` holds the counts in memory and writes them every ten
seconds, so no page waits for the database. A deploy writes what is held
before it stops; a crash loses at most ten seconds of views. After 5,000
different page-and-origin pairs in a day, a new one is counted against its
page with the referrer `(other)`, so made-up tags cannot fill the table. That
ceiling and the 300 an hour are each machine's own, and start again when it
restarts.

**Tagging a link.** Add
`?utm_source=newsletter&utm_medium=email&utm_campaign=advent-2026` to a
link you share. Give everybody the same tag: one made for a single person
would be the one way to single somebody out here.

The figures are openings, not visitors, and cannot be made into visitors.

---

## Where it shows up

The **Analytics** screen (`/admin/analytics`) shows all three over one
period: Rosaries by form and surface, and per day; devotions by event and
surface; and the website's pages, referring sites and campaigns. Its
figures are three admin-only actions, each one grouped in Postgres:
`Rosary.count_rosaries_by_form!/2`, `Rosary.count_devotions_by_event!/2` and
`Rosary.page_view_report!/2`, each taking a number of days or `nil` for all
time.

The admin dashboard, under **Where Rosaries are prayed** (countries and
cities), **Website or app** (Website, iOS app and Android app, with the
aloud-or-silently split under it), and the **From** and **How** columns of
**Recent completions**. Its figures are counted by Postgres, not by
reading rows: the headline counts are one aggregate, and the days and the
places are `Completion`'s grouped `:daily_counts` and `:place_counts`
actions. The dashboard reads them once, when its socket connects. An index
on `(meditation_set_id, completed_at)` serves the most-prayed ranking,
which counts each set's completions in the period.

Every period is `Rosary.period/1`: today and the days before it, in
Central calendar days from midnight, so "Last 7 days" on the dashboard and
"7 days" on the Completions screen it links to are the same count.

The dashboard's completion figures lead to the **Completions** screen
(`/admin/completions`): a period, filters by set, surface, country and
aloud in the query string, and the breakdowns by day, set, form, place,
surface and hour. It counts in Postgres too (`Completion`'s grouped
`:report_counts`), when its socket connects, and reads only the newest 25
rows (`:report`) for its table. Language is not shown: no client sends
it.

The location panel states how many completions in the period actually have a
place attached. Read it: the lookup is best-effort, so a ranking may cover a
fraction of the rows, and a country list drawn from a tenth of the
completions looks exactly like one drawn from all of them.

---

## Turning the lookup on and off

Geolocation is **off** by default and off in dev and test, so no address
leaves a development machine. Production turns it on through
`config/runtime.exs`:

| Variable | Default | Effect |
| --- | --- | --- |
| `GEOLOCATION_ENABLED` | `true` | `false` stops every lookup. Completions still record; they just have no place. |
| `GEOLOCATION_PROVIDER` | `ipapi_co` | `ip_api_com` switches provider. |

On the Droplet, in Abraham's shell set up as docs/PROD_ACCESS.md, "Opening
the shell", says:
set `GEOLOCATION_ENABLED=false` in `.env`, then

```bash
docker compose up -d --wait app
```

### About the provider

`ipapi.co` is the default because it answers over **HTTPS** without an API
key, on a free tier of 1,000 lookups a day. Answers are cached by prefix
for 24 hours, so somebody praying a novena from the same sofa costs one
lookup rather than nine. The cache is per-machine and is emptied by a deploy,
so a prefix can be looked up again after one (or once per machine, if
production ever runs more than one) - still far inside the daily allowance
at this volume. The hourly sweep adds at most 25 lookups an hour, 600 a day,
and usually close to none: it finds only rows whose lookup failed or that
the provider could not place, and a prefix the provider could not place is
answered from that machine's cache for a day, so it costs at most one
lookup per machine per day for the two days it is swept.

`ip_api_com` is more generous — 45 requests a minute — but its free tier is
**plaintext HTTP only**, which means every visitor's address crosses the
open internet in the clear. It is available and not the default.

If the daily cap is ever reached, lookups return nothing and completions
carry on being recorded without a place. Nothing breaks; the coverage number
on the dashboard drops, which is the point of showing it.

---

## Accuracy, honestly

IP geolocation is roughly city-level at best and frequently only correct to
the country. It commonly reports the location of an internet provider's
exchange rather than the person, and a VPN reports the VPN. It is good
enough to answer "is anyone praying this in the Philippines" and not good
enough to answer anything about an individual — which is the same property
that makes it safe to collect.

---

## Keeping tests and crawlers out

`priv/static/robots.txt` asks well-behaved crawlers away from the prayer
flow, the console and the API, and asks AI-training and SEO crawlers away
entirely.

That file is a request, not a fence, so the completion route is guarded in
the application as well — a crawler is refused on its user agent (by
`LumenViaeWeb.Plugs.GuardCompletions` in front of v1's route and GraphQL's,
and by the completion action's own first step, `Completion.NotAutomated`,
on `/api/v2`), and every address is rate limited by
the completion action (`LumenViae.Rosary.Completion.RateLimit`). See the
"Crawlers are kept out of the figures" and "Rate limits" sections of
[ARCHITECTURE.md](ARCHITECTURE.md).

### Our own tests

Nothing we run against the site should look like somebody praying. Two
rules, both applied to page views, completions and devotions, and to the
analytics tags in the page ([PUBLIC_SITE.md](PUBLIC_SITE.md), "Analytics
tags"):

| The request | Is answered | Is counted |
| --- | --- | --- |
| names a program in its user agent (`LumenViae.BotDetection`: curl, headless Chrome, Playwright, Lighthouse, the Claude desktop app's own browser) | pages as ever; `403 automated_client` for a completion or a devotion | no |
| says it is a test (`LumenViaeWeb.TestTraffic`) | exactly as a visitor's, `201` included | no |

To say it is a test:

- **a script or an app** sends the header `x-lumenviae-test: 1`, with the
  user agent it would really have: a program's agent is refused first, test
  or not, so a wrong one still shows;
- **a browser** opens any page with `?lv_test=1`. That sets the cookie
  `lv_test=1` for a year and opens the page at its plain address, so the
  marker is never shared with a link; `?lv_test=0` removes it. The site's owner can do
  the same to leave their own visits out. Claude in somebody's real Chrome
  must: nothing else tells it from them.

A test's completion passes every check, spends the hourly limit, is written
and is deleted in the same transaction (`Completion.DiscardTest`), and no
place is looked up. Its devotion is answered without touching the count.

Who sends it: `bin/prod-feature-check` (the hourly production check),
`bin/post-deploy-check`, and `scripts/e2e`, by the cookie.

**The apps, from their next versions.** Every iOS debug and simulator build
and every Android debug build must send `x-lumenviae-test: 1` on every
request to the API, or send no completions and events at all. A release
build must never send it: its Rosaries would not be counted, and nothing
would say so. Until those versions, a simulator's completion is counted as
an iPhone's.

### What was counted before

No row keeps a user agent, so an old test is only found by what its row
says. `LumenViae.Release.scripted_counts/1` lists the completions and
devotion counts whose user agent was neither app's (the surface `other`:
mostly scripts, but a real client without an agent too, so read the list;
a script that used v1's route is stored as `ios` and is not in it), and, with `prefixes:`, the completions of a network you name. It
deletes nothing until the same call carries `delete: true`, and then for
good. Run it on the Droplet as docs/PROD_ACCESS.md shows:

```
/app/bin/lumen_viae rpc 'LumenViae.Release.scripted_counts()'
/app/bin/lumen_viae rpc 'LumenViae.Release.scripted_counts(prefixes: ["203.0.113.0"])'
```

Page views are not in it: a row says the day, the page and where the reader
came from, so a script's opening cannot be told from a reader's.
