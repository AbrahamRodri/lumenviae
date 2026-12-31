# Instructions for Claude Code

## CRITICAL: NO EMOJIS 

**NEVER use emojis in any code, documentation, comments, or communication.**

This is a strict project requirement. Keep all text professional and emoji-free.

## Architecture

**IMPORTANT:** Before making any architectural decisions or creating new LiveViews, components, or modules, **always reference [ARCHITECTURE.md](docs/ARCHITECTURE.md)** for the project's architectural standards and patterns.

The ARCHITECTURE.md document defines:
- How the Ash domain is organised (resources, the `LumenViae.Rosary` code
  interface, the rules that span resources) and where a new query, field
  or resource goes
- LiveView organization and naming
- Component and template conventions, including the `_partials` pattern
- Design tokens (colors and fonts)

These rules are enforced by `test/lumen_viae/rosary/context_rules_test.exs`,
what the GraphQL API exposes by
`test/lumen_viae_web/graphql/schema_test.exs`, and what the v2 JSON:API
exposes by `test/lumen_viae_web/json_api/open_api_test.exs`, so breaking
them fails the build rather than drifting quietly.

### Ash

The domain is built on the Ash framework. Ash takes the domain, data and
API layers: resources, actions, validations, the Postgres data layer, the
GraphQL API, the v2 JSON:API (AshJsonApi), the version history
(AshPaperTrail) and the generic data browser at `/admin/data` (AshAdmin).
Phoenix LiveView stays the UI, with AshPhoenix forms (`Rosary.form_to_*`)
wherever a page creates or updates a record. New tables and columns come from `mix ash.codegen <name>`, never
a hand-written migration; read the generated migration before committing.

**Before writing Ash code** (a resource, an action, a calculation, a
policy, an AshPhoenix form, a GraphQL query) **read
[docs/USAGE_RULES.md](docs/USAGE_RULES.md)**: the Ash packages' own
guidance, generated from the dependencies by `mix usage_rules.sync`. Prefer
it over memory; Ash changes faster than training data. The GraphQL API's
conventions are in [docs/GRAPHQL.md](docs/GRAPHQL.md), the v2 JSON:API's
in [docs/JSON_API.md](docs/JSON_API.md), and what the iOS
app depends on in the REST API is in
[docs/IOS_API_CONTRACT.md](docs/IOS_API_CONTRACT.md).

## Development Guidelines

### When Creating New Features

1. **Read docs/ARCHITECTURE.md first** - Understand the established patterns before writing code
2. **Follow the directory structure** - Match module names to file paths as defined in docs/ARCHITECTURE.md
3. **Go through `LumenViae.Rosary`** - It is the domain's only public entry point. Never name a resource, call `Ash` on one, build an `AshPhoenix.Form` for one, or touch the Repo from outside `lib/lumen_viae/rosary/`: add a code interface (`define`) to the domain instead. Reads are bang-only (`list_meditations!/0`); writes return `{:ok, record}` or `{:error, %Ash.Error.Invalid{}}`. The Divine Office domain works the same way: everything goes through `LumenViae.Office`, and its internals stay inside `lib/lumen_viae/office/`
4. **Break up complexity** - Never create monolithic views (see docs/ARCHITECTURE.md for patterns)
5. **Separate concerns** - Queries are read actions, filters, calculations and aggregates on the resource that owns the table; a rule spanning resources is an expression on the resource it belongs to; presentation-only filtering belongs next to the LiveView

### When Refactoring

1. **Reference docs/ARCHITECTURE.md** - Align existing code with documented patterns
2. **Extract components** - Break large LiveViews into smaller, focused components
3. **Create helper modules** - Move complex logic to dedicated helper files
4. **Fragment templates** - Use private functions for complex template sections

### Code Organization

Follow the patterns documented in docs/ARCHITECTURE.md for:
- LiveView module structure
- Component hierarchy and nesting
- File and directory naming
- Template organization (embedded vs. separate files)
- Public API definitions for complex components

## Project-Specific Notes

This is a Phoenix LiveView application for **Lumen Viae** - a traditional Rosary meditation website.

### Key Features
- Five mystery categories: Joyful, Sorrowful, Glorious, Luminous, and the
  Seven Sorrows of Mary
- Meditation library with flexible curation
- Many-to-many relationship between meditation sets and meditations, with
  the prayer order carried on the join row
- ElevenLabs narration generated at import, once per narration voice
  (each on its own model and settings), stored in S3 at
  `voices/<voice>/<filename>`. The voices are the `:narration_voices` list
  in `config/config.exs`; see
  `LumenViae.Rosary.Voices` and docs/CSV_IMPORT_GUIDE.md
- The spoken Rosary: every prayer, mystery announcement and Scriptural
  Rosary verse recorded in each narration voice, so the app can pray a
  whole Rosary aloud. The clips are `LumenViae.Rosary.PrayerAudio`, served
  by `GET /api/rosary/audio?voice=`, recorded with
  `mix lumen_viae.generate_rosary_audio` (dry-run it first), checked and
  listened to at `/admin/rosary-audio`, and prayed on the website by the
  prayer page's player, which says every prayer aloud. The prayer text and verses are the app's; change
  both together, and keep `PrayerAudio.script/3` in the app's order. See
  docs/SPOKEN_ROSARY.md. When the wording
  changes, run the task from the branch **before** deploying it: the
  deployed manifest names the new files at once, and until they exist
  the app says that prayer from its old copy, or skips it on a device
  that never had one
- The Prayer Book and the Chant Library served to the apps as two
  documents, `GET /api/v2/prayer-book` and `GET /api/v2/chant-library`,
  with every chant recording and score page on S3 at a content-addressed
  URL. The Prayer Book is edited in the console (`/admin/prayer-book`):
  its tables are filled once from `priv/library/prayer_book.json`, which
  changes nothing after that. The chants' words are edited in
  `priv/library/` (`LumenViae.Rosary.Library`); a new chant's files come from the iOS repo's
  `Tools/Chants/generate.py`, and `mix lumen_viae.upload_chants` puts them
  on S3 and writes their URLs. See docs/JSON_API.md, "The Prayer
  Book and the Chant Library"
- The 33-day Consecration served to the apps as a third library
  document, `GET /api/v2/consecration`, from
  `priv/library/consecration.json`: its phases, 34 days of readings and
  journal prompts, its prayers in English and Latin and the feasts of
  Mary it may end on. A reader's progress and journal stay on the
  device. See docs/JSON_API.md, "The Consecration"
- St. Louis de Montfort's True Devotion, the whole book (Faber's
  translation), as a fourth library document, `GET /api/v2/true-devotion`,
  from `priv/library/true_devotion.json`. See docs/JSON_API.md, "True
  Devotion"
- St. Carlo Acutis's page (his life, devotions, timeline, rule, sayings
  and prayer) as a library document, `GET /api/v2/carlo-acutis`, from
  `priv/library/carlo_acutis.json`. See docs/JSON_API.md, "St. Carlo
  Acutis"
- The Marian Library (six shelves of readings on Our Lady and her feasts
  of the year) as a library document, `GET /api/v2/marian-library`, from
  `priv/library/marian_library.json`. See docs/JSON_API.md, "The Marian
  Library"
- The Spiritual Reading catalogue (five public-domain books, their
  Gutenberg and LibriVox numbers and the rules that cut and align each
  edition) as a library document, `GET /api/v2/spiritual-reading`, from
  `priv/library/spiritual_reading.json`; the apps fetch the books
  themselves, and the website reads them from the copies the release
  carries, `priv/library/books/pg<id>.txt`, written by
  `mix lumen_viae.store_books` (`SpiritualReading.Stored`; Project
  Gutenberg only for a book with no copy), for its pages
  (`Rosary.read_spiritual_book!/2`, held in memory per machine), and each recording's track list from LibriVox's
  API (`https://librivox.org/api/feed/audiobooks/`,
  `Rosary.read_spiritual_recording!/2`, `LumenViae.Rosary.SpiritualReading.Recording`:
  one fetch per book in a task no page owns, failures held, no redirects,
  a 1 MB cap); the recordings themselves stream in the visitor's browser
  from the Internet Archive (`archive.org`). Keep the privacy policy's
  paragraphs on both current. See docs/JSON_API.md, "Spiritual Reading"
- Completion analytics carrying an approximate place, taken from the
  request's address with nobody prompted for anything. See
  docs/COMPLETION_ANALYTICS.md, and edit the privacy policy in the same
  change as any code that widens what is collected
- Three analytics tags on the public website only: Cloudflare Web Analytics
  always, Google Analytics and Microsoft Clarity only after the visitor
  accepts the cookie banner (`LumenViaeWeb.Components.SiteTags`). See
  "Analytics tags" in docs/PUBLIC_SITE.md
- **Testing production must not count.** Before walking the live site in a
  browser, open `https://www.lumenviae.org/?lv_test=1` first; a script or an
  API call sends `x-lumenviae-test: 1`. See "Our own tests" in
  docs/COMPLETION_ANALYTICS.md
- The public website is the Rosary, the Prayer Book, Hours of Prayer, the Daily Missal, True Devotion, Explore and Spiritual Reading: home (today's mysteries and
  today's sets), `/mysteries` (the mysteries in Scripture), each category
  page with "Your Rosary Today" (the voice choice), the
  prayer page (the app's simple Rosary: one player that says the whole
  Rosary aloud a prayer at a time, the line being read lit where the
  recording is timed, in meditation, scriptural or holy form, the prayers'
  speed, English or Latin prayers, optional closing prayers, streak
  milestones), the set-less
  `/mysteries/:category/pray` (its completion has a form and a category in
  place of a set), the iPhone app's
  page at `/app` (real app screenshots; see "The app page" in
  docs/PUBLIC_SITE.md), and the privacy policy; and the Prayer Book, the
  app's Prayers tab as its first page on the web (`/prayers`, a chapter at
  `/prayers/topics/:id`, a prayer at `/prayers/:id`); and Hours of
  Prayer, the Divine Office as the app's (`/hours`, another day at
  `/hours/:date`, an hour at `/hours/:date/:hour`, a month at
  `/hours/calendar/:year/:month`), read through `LumenViae.Office`; and
  the Daily Missal, the 1962 Mass as the app's (`/missal`, another day at
  `/missal/:date`, the Order of Mass at `/missal/order-of-mass`, a month
  at `/missal/calendar/:year/:month`), its texts fetched from Missale Meum
  (`www.missalemeum.com`) by the server, never the visitor's browser, and
  cached through `LumenViae.Office`; and
  True Devotion, the book read as the app reads it (`/true-devotion`, a
  chapter at `/true-devotion/:chapter_id`, the reader's place and
  bookmarks kept in the browser only); and the 33-day Consecration as
  the app's tab (`/consecration`, a day at `/consecration/days/:n`, the
  Act made at `/consecration/act`), its plan kept in the browser alone;
  and Explore (`/explore`), the app's directory and its one search over
  the mysteries, the Prayer Book, the chants and the meditation sets, in
  `?q=`, and Spiritual Reading, the app's shelf (`/spiritual-reading`, a book at
  `/spiritual-reading/:book_id`, a chapter at
  `/spiritual-reading/:book_id/:chapter`, counted from 1), the text fetched
  from Project Gutenberg by the server, its LibriVox recording heard on the
  book's pages (Hear this read, the listen chips, the player), the reader's place kept in the
  browser only. Read
  docs/PUBLIC_SITE.md before touching a public page
- Retired pages (dashboard, How to Pray, True Devotion, St. Carlo,
  Feedback) live in `archive/`, outside the build, and their addresses
  301 to `/` through `RedirectController`. Do not maintain or link them;
  `archive/README.md` says how to bring one back
- Public-domain woodcuts for every mystery
  (`priv/static/images/woodcuts/manifest.json`, `<.woodcut_plate>`; see
  docs/WOODCUTS.md), WebP variants of static images (docs/IMAGES.md) and of
  uploaded artwork (`image_variant_widths`), and per-page titles, previews
  and structured data (`LumenViaeWeb.PageMeta`, docs/PAGE_META.md)
- An end-to-end smoke test in `scripts/e2e/` (Playwright, phone and
  desktop widths); run it against a dev server before merging public-site
  work
- Admin interface for managing meditations and sets
- JSON API consumed by the iOS app. Its shape is a contract with every
  installed build: see docs/IOS_API_CONTRACT.md before changing any
  response under `/api`
- A GraphQL API at `/api/graphql` (AshGraphql), alongside the REST API,
  not instead of it. Its whole schema is committed as
  `priv/graphql/schema.graphql`; see docs/GRAPHQL.md
- A versioned JSON:API at `/api/v2` (AshJsonApi), serving what GraphQL
  serves, with an OpenAPI document committed as `priv/openapi/v2.json`
  for generating the app's Swift client; see docs/JSON_API.md. Any change
  to what it exposes is a diff in that file
- An MCP server at `/mcp` for an admin's own Claude (AshAi, OAuth sign-in
  with the console's password), doing what the console does through the same
  actions, as that admin; see docs/MCP.md. A new console capability gets a
  tool there too
- The pre-Vatican II Divine Office under `/api/office`, assembled by the
  open-source Divinum Officium engine and cached - see docs/OFFICE_API.md
  and the Office domain section of docs/ARCHITECTURE.md
- A Rosary prayed together live (`LumenViae.Together`, the Phoenix channel at
  `/together/websocket`): the iPhone that leads sends its choices and its
  place, the others play the same recordings in step. Held in memory alone,
  never in the database or the logs. Its messages are a contract with
  installed apps: docs/PRAY_TOGETHER.md
- The website's Daily Missal reads Missale Meum's API
  (`https://www.missalemeum.com/en/api/v5`) from the server, as Hours of
  Prayer reads Divinum Officium; no visitor's browser calls it. One fetch per cold key in a task no page owns, cached a month,
  failures held, no redirects, a 2 MB cap (`LumenViae.Office.Missal`).
  Keep the privacy policy's paragraph on it current
- Traditional Latin Mass aesthetic (Navy/Gold color scheme)
- Event registration (`Signup`, `lib/signup/` and `lib/signup_web/`): a
  module walled off from the rest so it can become its own app, with its
  own Postgres schema `signup`, its own look and three seams. Public pages
  at `/e/:slug`, `/t/:token` and `/retreat`; organizers at `/organize`.
  Never name a Lumen Viae module from inside it outside `Signup.Host` and
  `SignupWeb.Host`. See docs/SIGNUP.md

### Database Structure
- `mysteries` - The mysteries of the Rosary, grouped by category, each with
  the app's name, fruit and key verse; `key` (`<category>_<order>`) is how
  the app and every section of the Rosary's content name one
- `category_cards` - A category card's own painting, for a category whose
  card is not one of its mysteries' paintings (the Seven Sorrows' Pieta)
- `paintings` - The paintings the apps show, by the name of the copy the
  iOS app carries; the name never changes
- `painting_assignments` - Which painting a prayer, topic, order, hour,
  novena, antiphon, chant, mystery or category is shown with
  (`LumenViae.Rosary.PaintingSubjects`). Both are served at
  `/api/v2/paintings`
- `book_prayers`, `book_chapters`, `book_orders`, `book_antiphons`,
  `book_novenas` - The Prayer Book, an entry a row; `key` is the id the
  apps know it by and never changes
- `library_editions` - The version and date of a library document kept in
  the database; only the Prayer Book so far
- `meditations` - Individual meditations tied to mysteries
- `meditation_sets` - Curated collections of meditations
- `meditation_set_meditations` - Join table with ordering
- `meditation_narrations` - One row per (meditation, voice) recording and
  its S3 key; `meditations.audio_url` is the recording's filename
- `image_variant_widths` on `authors`, `category_cards`, `meditation_sets`,
  `mysteries` and `paintings` - the WebP widths stored beside an uploaded image; pages
  offer only those, so an image without variants shows its original
- `rosary_completions` - Completion analytics, including the form of the
  Rosary (its set is null for one prayed without a set), approximate
  location, surface (web, iOS or Android) and a truncated IP prefix. The full
  address is never stored
- `oauth_clients`, `oauth_authorization_codes`, `oauth_refresh_tokens`,
  `oauth_consents` - who has connected to the MCP server, reached only
  through `LumenViae.Accounts`
- `devotion_tallies`, `page_view_tallies` - Daily counts of the apps' other
  devotions and of the website's page views. Counts only: never add a
  column that could tell one person from another
- `meditations_versions`, `meditation_sets_versions`, `mysteries_versions`,
  `authors_versions`, `paintings_versions`, `painting_assignments_versions`
  and the five `book_*_versions` -
  AshPaperTrail's snapshot of every change to those eleven resources, named by the action that made it

Every table is reached through `LumenViae.Rosary`. The category vocabulary
lives in `LumenViae.Rosary.Categories` and the set label vocabulary in
`LumenViae.Rosary.Labels` - never inline those lists.

### The Admin Console
Everything under `/admin` is a console with its own design language and its
own root layout (no site header, no footer). It uses the `--color-admin-*`
tokens, Work Sans only, and the `LumenViaeWeb.Components.Admin` vocabulary
(`<.admin_page>`, `<.panel>`, `<.metric>`, `<.field>`, `.admin-btn`,
`.admin-table`). Never use a public-site colour or font inside it, or a
console token outside it. See the admin console section in
docs/ARCHITECTURE.md before touching an admin screen.

Admins sign in at `/admin/login` with an email and password
(AshAuthentication's password strategy, `LumenViae.Accounts`). There is no
sign-up and no reset email. A signed-in admin adds admins and replaces
passwords on `/admin/admins`, each write asking for their own password
again; the first admin comes from a production shell with
`LumenViae.Release.create_admin(email)`, and
`LumenViae.Release.reset_admin_password(email)` still works there
(docs/PROD_ACCESS.md). Every change to a mystery, meditation, set or author
records which admin made it, and its edit page has a History panel that can
restore an earlier version.

Local development skips the login (`config :lumen_viae, :skip_admin_auth,
true` in `config/dev.exs`) by signing in the seeded dev admin, so `/admin`
opens straight from the browser and the policies still run with a real
actor.

### Authorization
Every resource has Ash policies: an admin may do anything, the public may
read only what is visible and record a completion. Pass the actor on every
domain call (`actor: @current_admin` in the console and the public
LiveViews); REST, GraphQL and `/api/v2` run with no actor.
`authorize?: false` belongs only in mix tasks, `LumenViae.Release`, seeds
and the few system writes docs/ARCHITECTURE.md lists, each with a comment saying why. Read "Who may
do what" in docs/ARCHITECTURE.md before adding an action or a policy.

### Styling
- Tailwind CSS v4 with a custom theme in `assets/css/app.css`
- The public site is "Candlelit", the iOS app's default theme: every page
  is night (`bg-night`, cards `night-raised`), text `ink-light` and
  `ink-muted`, one accent `gilt` for every label, kicker and action (the
  filled button is gold with night text), and `sky` for links in running
  text.
- Vellum is for long-form reading only: the meditation on the prayer page
  (the reader can switch it to night in the settings pane), the Scripture
  passages on /mysteries and the privacy policy body. On vellum use only
  `vellum-ink`, `vellum-muted` and `vellum-gold`; never gilt, sky or ink.
- Fonts: Cinzel (`font-display`) for every heading, label and button;
  headings are written in title case and never uppercased, labels and
  buttons are uppercase and tracked (`.kicker` is the small label). EB
  Garamond (`font-garamond`) for everything read, its italic for every
  quiet line. No public text below 12px, every control at least 44px.
  Cinzel Decorative, Ovo and Work Sans are admin-only. The two public fonts
  are self-hosted in `priv/static/fonts`: Cinzel 400 to 600, EB Garamond
  500 and 600 and EB Garamond italic 500, and no other weight; see the
  fonts block in `app.css`.
- The logo is a gold lancet arch holding a four-pointed star, `<.logo />`
  (the header shows its `:lockup` with the LUMEN VIAE wordmark, the footer
  its `:symbol`). The art in `priv/static/images/logo/` is final: never
  redraw or recolour it. The favicons, icons and `site.webmanifest` in
  `priv/static` are the same mark; `og-image.png` is the share card that
  carries it (the store art's, from the iOS repo's
  `Tools/AppStore/screenshots/compose`).
- `navy`, `gold`, `parchment`, `cream` and `brown` are the console's
  colours now; never use them on a public page.
- Shared vocabulary: `<.gold_cta>`, `.btn-outline-gold`, `<.sacred_divider>`,
  `<.arch_frame>`, `.hairline-card`, `.reading-vellum`, `.kicker`, and
  `WoodcutPlate` for the woodcuts (at most one per screen) - see the design
  tokens section in docs/ARCHITECTURE.md.
- Use the Tailwind tokens (`text-ink-light`, `bg-night-raised`,
  `font-display`), never raw hex values. Every text pair clears 4.5:1;
  the ratios are in the design tokens table in docs/ARCHITECTURE.md.

### Local Development
Start the server with `./dev.sh`, not `mix phx.server` - it loads `.env`
first, and without the AWS credentials the audio players silently vanish.
The dev server listens on port 8080.

A worktree set up with `wt-env up api <worktree>` (the workspace
`CLAUDE.md`) has its own environment in `.wt.env`: `PORT` (8081 and up), `DEV_DATABASE` (a
copy of `lumen_viae_dev` it can migrate freely) and `MIX_TEST_PARTITION`
(its own test database). `_build` and `deps` are cloned from `api/`, so the
first compile is incremental. `./dev.sh` loads `.wt.env`, and worker
sessions start with it loaded. Use those values; do not run a server on
8080 or tests on `lumen_viae_test` from a worktree.

Anywhere else every checkout shares `lumen_viae_dev`; to run or migrate a
branch without touching it, copy it (`createdb -h localhost -U postgres -T
lumen_viae_dev <name>`) and set `DEV_DATABASE=<name>`. In tests, give each
checkout its own `MIX_TEST_PARTITION`.

The dev server carries Tidewave (an MCP server for coding agents, registered
in `.mcp.json` through `mix tidewave.proxy`; pass your server's port) and
LiveDebugger (port 4007 or the next free one), and `/admin/live` has an
Ecto Stats page. See docs/DEV_TOOLS.md.

## Meditation CSV Imports

Batch imports run through `LumenViae.Curation.CsvImport` (shared by the
admin upload UI at `/admin/meditations/import`, the `mix lumen_viae.import`
task, and `LumenViae.Release.import_csv/2` for production releases).

**MANDATORY: Always dry-run an import before running it for real.**

```
mix lumen_viae.import path/to/file.csv --dry-run
mix lumen_viae.import path/to/file.csv
```

Never run a real import (with audio generation or DB writes) unless the
dry run completed with zero errors. Audio generation requires
ELEVEN_LABS_API_KEY and AWS credentials in the environment; `--skip-audio`
imports text only. See docs/CSV_IMPORT_GUIDE.md for the CSV format,
including the meditation set columns (set_name, set_category,
set_description, set_labels, order).

Generated import CSVs belong in `priv/repo/imports/` (gitignored -
meditation content stays out of version control).

**When curating meditation content, always follow
docs/MEDITATION_CURATION_GUIDE.md.** Key rules: verbatim public domain
text only; excerpts must stand alone (named subjects and established
scene from the first sentence - never open on a bare "He" or "She");
focus on one aspect of the mystery, going longer when context requires
it; format content with paragraph breaks so it reads and narrates well.

## Remember

**Always check docs/ARCHITECTURE.md before:**
- Adding a query, a field, or a resource to the domain
- Creating new LiveViews or components
- Organizing files and directories
- Structuring complex pages
- Picking a color or a font

Following these architectural patterns ensures consistency, maintainability, and alignment with the codebase standards.
