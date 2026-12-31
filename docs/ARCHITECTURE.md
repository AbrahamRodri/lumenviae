# Lumen Viae Architecture

How this codebase is organized, and the rules that keep it that way. Read
this before adding a module, a query, or a page.

## Contents

1. [The shape of the app](#the-shape-of-the-app)
2. [The domain](#the-domain)
3. [Rules that span resources](#rules-that-span-resources)
4. [Value modules](#value-modules)
5. [Services above the domain](#services-above-the-domain)
6. [Background jobs](#background-jobs)
7. [The Office domain](#the-office-domain)
8. [The Ops domain](#the-ops-domain)
9. [The web layer](#the-web-layer)
10. [The prayer page](#the-prayer-page)
11. [Components](#components)
12. [Templates and partials](#templates-and-partials)
13. [Where does this go?](#where-does-this-go)
14. [Design tokens](#design-tokens)
15. [The admin console](#the-admin-console)

---

## The shape of the app

Three layers, and dependencies only ever point downward:

```
lib/lumen_viae_web/     LiveViews, controllers, JSON views, the GraphQL schema, the v2 JSON:API router, components
lib/lumen_viae/         domains (Rosary, Accounts, Office, Ops), services, infrastructure
lib/mix/tasks/          command-line entry points
```

```
lib/lumen_viae/
├── rosary.ex                  the Rosary domain: an Ash.Domain, and the domain's only public API
├── rosary/
│   ├── mystery.ex             resource, table mysteries
│   ├── meditation.ex          resource, table meditations
│   ├── meditation/            its validation, change and GraphQL calculation modules
│   ├── meditation_set.ex      resource, table meditation_sets
│   ├── meditation_set/        its label rules and byline calculations
│   ├── set_membership.ex      resource, table meditation_set_meditations
│   ├── narration.ex           resource, table meditation_narrations: one voice's recording of one meditation
│   ├── author.ex              resource, table authors
│   ├── completion.ex          resource, table rosary_completions
│   ├── completion/            how a completion is stamped, which app sent it, and the visible-set check
│   ├── devotion_tally.ex      resource, table devotion_tallies: a day's count of one devotion in the apps
│   ├── page_view_tally.ex     resource, table page_view_tallies: a day's count of one website page
│   ├── page_view_tally/       buffer.ex: the counts held until written; origin.ex: what is kept of a referrer and tags
│   ├── completion_forms.ex    value module: the forms of the Rosary a completion can record
│   ├── devotion_events.ex     value module: the devotions the apps may count
│   ├── app_version.ex         value module: what an app's version may look like
│   ├── narration_voice.ex     resource with no table: the configured voices, for GraphQL
│   ├── spoken_rosary.ex       resource with no table: the spoken Rosary manifest, for GraphQL
│   ├── rosary_content.ex      resource with no table: the Rosary's words as one document, for the APIs
│   ├── rosary_script.ex       resource with no table: one Rosary's script, expanded, for the APIs
│   ├── prayer_book.ex         resource with no table: the Prayer Book's words as one document, for the APIs
│   ├── prayer_book/book.ex    the book as it stands: built from its tables, or the shipped file until they are filled
│   ├── book_prayer.ex, book_chapter.ex, book_order.ex, book_antiphon.ex, book_novena.ex
│   │                          resources, tables book_*: the Prayer Book's prayers, topics, orders, songs to Mary and novenas
│   ├── book_entry/            what those five share: key, place, history, policies, and the check of the whole book
│   ├── library_edition.ex     resource, table library_editions: the version and date of a document kept in the database
│   ├── chant_library.ex       resource with no table: the Chant Library, with its files' URLs, for the APIs
│   ├── chant_score.ex         a score page (.lvscore) fetched from the bucket for the site's full score (Rosary.fetch_chant_score_page/1)
│   ├── rosary_content/        the content document's sections, one calculation each, and current.ex: its version and date (stamp/2)
│   ├── rosary_script/         expand.ex: a script's arguments read, refused when unknown, and expanded
│   ├── artwork.ex             value module: licences, field lists and framing arithmetic
│   ├── artwork/fragment.ex    the artwork columns and their two actions, shared by set, author, mystery and category card
│   ├── artwork/published.ex   the published-artwork calculation (alt text and a licence) and the API's artwork shape
│   ├── category_card.ex       resource, table category_cards: a category card's own painting (the Sorrows' Pieta)
│   ├── painting.ex            resource, table paintings: one of the apps' paintings, by the name they know it under
│   ├── painting_assignment.ex resource, table painting_assignments: which painting a prayer, topic, chant or mystery is shown with
│   ├── painting_library.ex    resource with no table: both as one document, for the APIs
│   ├── painting_subjects.ex   value module: everything an app shows with a painting, as `<kind>:<id>`
│   ├── categories.ex          value module: mystery category vocabulary
│   ├── labels.ex              value module: meditation set label vocabulary
│   ├── voices.ex              value module: narration voices and the S3 key layout
│   ├── prayer_audio.ex        value module: the spoken Rosary's clips and their S3 keys
│   ├── content.ex             value module: the Rosary's words, from priv/rosary_content/
│   ├── content/script_check.ex  what script.json must hold, checked as Content compiles
│   ├── library.ex             value module: the Prayer Book and the Chant Library, from priv/library/
│   └── library/               check.ex (what the files must hold), current.ex and section.ex (the two resources' read and sections)
├── office.ex                  the Office domain (see below)
├── office/
├── ops.ex                     the Ops domain: the app looking at itself (see below)
├── ops/
├── curation/                  batch services over the domain's public API
│   ├── csv_import.ex
│   ├── csv_update.ex          edit shipped meditations in place, re-record
│   ├── audio_regeneration.ex
│   ├── narration_relocation.ex  one-time move into the voices/ layout
│   ├── rosary_audio_generation.ex  records the spoken Rosary in every voice
│   ├── chant_upload.ex        puts the chant recordings and scores on S3, writes their URLs
│   ├── painting_seed.ex       puts the iOS app's paintings on S3, then in the library
│   └── artwork_upload.ex
├── audio/                     ElevenLabs narration
│   ├── eleven_labs.ex
│   ├── pipeline.ex
│   └── tts_text.ex
├── images/inspector.ex        image headers: format and dimensions
├── storage/s3.ex              S3 uploads, pre-signed and public URLs
├── services/geolocation.ex    IP to approximate location
├── central_time.ex            US Central offsets, calculated not looked up
├── liturgical_calendar.ex     which mysteries a day calls for, on both weekly schedules
├── repo.ex                    the Ecto repo, through AshPostgres
└── release.ex                 production tasks without Mix
```

The eleven resources a curator edits (Mystery, Meditation,
MeditationSet, Author, Painting, PaintingAssignment and the Prayer Book's
five) also have a version resource beside them in the
domain (`Mystery.Version` and so on, generated by AshPaperTrail): a row per
create, update and destroy, holding the whole record, so an edit to a
saint's verbatim text can always be seen and reversed.

---

## The domain

The Rosary domain is an [Ash](https://hexdocs.pm/ash) domain. The data,
the rules about it and the three APIs over it are described on the
resources; `LumenViae.Rosary` is the one way in.

### Resources, and what they are allowed to know

A resource is one table: its attributes, its relationships to the other
resources, the actions that read and write it, and the validations,
changes, calculations and aggregates those actions use. Everything a
resource knows about its own table is on the resource, so there is never a
question about where a rule lives, and never two places applying it.

A resource may name the others, because relationships have to, and a
calculation or filter may follow a relationship as far as it needs to.
That is the whole of the composition story: see "Rules that span
resources" below.

Four things are deliberately not on the resources. The category, label,
licence and voice vocabularies are value modules, because templates and
forms need them too. Signing a narration's URL is a function on the
domain, because it talks to S3. The figures the admin dashboard draws are
functions on the domain, because they fold what the resources answer.
Authorization, on the other hand, *is* on the resources, as Ash policies:
see "Who may do what" below.

### The domain is the only way in

Nothing outside `lib/lumen_viae/rosary/` names a resource, calls `Ash` on
one, builds an `AshPhoenix.Form` for one directly, or touches the Repo or
`Ecto.Query` for Rosary data. LiveViews, controllers, mix tasks, the
release module, the curation services, the GraphQL schema and the v2
JSON:API router all talk to
`LumenViae.Rosary` and nothing deeper.

Most of what `LumenViae.Rosary` offers is a *code interface*: one function
per action, declared in its `resources` block and named for what it does
rather than for the resource it runs on.

```elixir
resource LumenViae.Rosary.Meditation do
  define :list_meditations, action: :detailed, functions: @read
  define :get_meditation, action: :detailed, get_by: [:id]
  define :create_meditation, action: :create
  define :update_meditation, action: :update
  define :archive_meditation, action: :archive
end
```

Three conventions follow from that, and every caller leans on them:

- **Reads are bang-only.** `list_meditations!/0`, `list_visible_meditation_sets!/0`
  and the rest are defined with their raising form only, so they hand back
  the list itself, as they always did. `get_*!/1` raises an error that
  Plug renders as a 404. A stale call to a non-bang read name is a compile
  warning, not a tuple where a list was expected.
- **Writes return tuples.** `create_meditation/1`, `update_meditation/2`,
  `delete_meditation/1` and the rest return `{:ok, record}` or
  `{:error, %Ash.Error.Invalid{}}`. `Rosary.error_summary/1` prints an
  error as `"field: message; ..."` for a report, and `Rosary.error_details/1`
  reads it as `%{field => [messages]}` for the API's envelope. Both read
  the error the way an AshPhoenix form does, so a form, a report and a
  response never describe one failure three ways.
- **Forms and dry runs come from the same interface.** A page that creates
  or updates a record builds its form with `Rosary.form_to_<function>`
  (`form_to_update_meditation(meditation, as: "meditation")`) and submits
  it with `AshPhoenix.Form.submit/2`. A service that wants to validate
  without writing, as the CSV import's dry run does, asks for the
  changeset with `Rosary.changeset_to_<function>` and reads `valid?` and
  `errors`. Neither names the resource.

What stays an ordinary function on the domain is the composition no action
can express: signing narration URLs, the artwork a set actually shows
(`artwork_record/1`), the completion figures.

### These rules are tested

`test/lumen_viae/rosary/context_rules_test.exs` reads the source tree
(`lib/` and `priv/repo/seeds.exs`) and fails the build when:

- anything outside `lib/lumen_viae/rosary/` names a module beneath
  `LumenViae.Rosary` other than the value modules: a resource, a module
  beneath one (`Completion.RateLimit`, `Meditation.Version`), an error, a
  type. A module counts as named in any of its three forms: the full name,
  a brace alias (`alias LumenViae.Rosary.{Meditation, Voices}`) and the
  short form after `alias LumenViae.Rosary` (`Rosary.Meditation`);
- anything outside a domain (Rosary, Office, Accounts, Ops) calls any
  function under `Ash`, names `Ash.Query`, `Ash.Changeset` or
  `Ash.ActionInput`, or builds an `AshPhoenix.Form` itself. `Ash.Error`,
  `Ash.PlugHelpers` and `Ash.UUID` may be called anywhere; two calls are
  allowed by name, the dev-only `Ash.Resource.put_metadata` in
  `plugs/require_admin.ex` and the `Ash.Resource.Info` reads with which
  `json_api/open_api.ex` corrects the generated OpenAPI document;
- anything but the Repo module, `release.ex`, the domain's grouped counts
  (the files under "Reporting" below), the Office and Ops domains and
  `curation/audio_jobs.ex` uses `Repo.`, `Ecto.Query` or imports Ecto, or
  `audio_jobs.ex` queries anything but `Oban.Job`;
- a resource composes with a hand-written join instead of a relationship;
- anything outside `lib/lumen_viae/office/` names an Office module
  (`application.ex`, which starts the cache, excepted), or anything
  outside `lib/lumen_viae/accounts/` names an Accounts resource (the
  router's `auth_routes` and the content resources' `belongs_to_actor`
  excepted);
- the resources in the tree and the list in the test differ.

Documentation does not count: `@moduledoc`, `@doc`, `@typedoc` and
`@shortdoc` strings and whole-line comments are stripped before a file is
read, so a doc may name the internal module it describes. Each check is a
function from a source string to its offenders, and the test proves on
short snippets that every form above is caught. A rule that is only
written down survives as long as everyone remembers it; this one fails the
build.

### Who may do what

Every resource runs `Ash.Policy.Authorizer`, so every call is authorized
against an actor, and a call with no actor is the public. There are two
kinds of actor: nobody (`nil`, a visitor, the iOS and Android apps, GraphQL, `/api/v2`) and an
admin (`LumenViae.Accounts.Admin`, signed in to the console). Every
resource's policies begin with `bypass LumenViae.Accounts.Checks.ActorIsAdmin`,
so an admin may do anything. Everyone else gets this, and nothing more:

| Resource | Without an admin |
| --- | --- |
| MeditationSet | read the sets that are `visible?` |
| SetMembership | read the memberships of a visible set |
| Meditation | read one that is not archived and is in at least one set (a draft in no set is private, audio included; one in a hidden set stays readable so a set saved on a device keeps its narration); `:audio_for`, which signs the same ones |
| Narration | read one whose meditation is not archived |
| Mystery, Author, CategoryCard, Painting, PaintingAssignment | read (a painting is served only once published) |
| BookPrayer, BookChapter, BookOrder, BookAntiphon, BookNovena, LibraryEdition | read |
| NarrationVoice, SpokenRosary, RosaryContent, RosaryScript, PrayerBook, ChantLibrary, PaintingLibrary | the reads the APIs make: `:offered` and `:retired`, `:for_voice`, `:current`, `:expand`. Their primary reads are AshAdmin's |
| Completion | `:record` and `:record_from_app` only, never read; the place lookup job may `:read` and `:add_place`, and its hourly sweep `:awaiting_place` (see below) |
| DevotionTally | `:count_from_app` only, never read |
| PageViewTally | nothing; its buffer writes with authorization off (see below) |
| Office.Breviary | its generic actions |
| Ops.Maintenance | nothing; its acts are an admin's (`test/lumen_viae/ops/ops_test.exs`) |
| RemovedArtwork, ArtworkToReplace | nothing; the console's Images screen alone |
| Console.Catalogue, Console.Recordings, Console.Reports | nothing; the MCP server's tools (docs/MCP.md) |
| Admin, Token | nothing; AshAuthentication's own sign-in reads bypass |
| OauthClient, OauthAuthorizationCode, OauthRefreshToken, OauthConsent | nothing, and nothing for an admin either: AshAuthentication's OAuth server alone (see "The Accounts domain") |
| the PaperTrail version resources | nothing |

Every write other than recording a completion and counting a devotion is
admin only. The public
actions (`MeditationSet.:visible` and the rest) still filter as they did,
so the policy and the action agree, and a policy is the second filter, not
the only one.

`visible?` is built on two `exists` aggregates with `authorize? false`.
That is load-bearing: an *authorized* "has an archived meditation" check
runs as the anonymous actor, who cannot read archived meditations, so it
would always be false and hidden sets would appear. Any new rule that
asks about rows the public cannot read must do the same.

**Passing the actor.** Every `LumenViae.Rosary` function that calls Ash
takes a trailing `opts` and passes `actor:` or `authorize?:` through.

- Admin LiveViews pass `actor: @current_admin` on every read, write and
  `form_to_*`.
- Public LiveViews pass `@current_admin`, which is `nil` for a visitor, so
  an admin browsing the site sees it as an admin would.
- REST controllers, GraphQL and the v2 JSON:API have no session (the
  `:api`, `:graphql` and `:json_api` pipelines), so they always run as
  nobody. GraphQL stays sessionless on purpose: reading
  the cookie on a CSRF-free JSON endpoint would make any future admin
  mutation forgeable.
- The MCP server at `/mcp` runs as the admin whose token it was given, set
  by AshAuthentication's `BearerPlug`, and refuses a request without one.
- AshAdmin at `/admin/data` runs as the signed-in admin, through
  `LumenViaeWeb.AshAdminActor`, with its actor picker hidden.

**`authorize?: false` is allowed in exactly these places,** each with a
comment giving the reason: mix tasks, `LumenViae.Release` and
`priv/repo/seeds.exs` (whoever holds that shell already holds the
database); the narration jobs (`Curation.Jobs.NarrateMeditation`), which
finish a recording that an admin or an operator was authorized to ask for
when they enqueued it, and run after that person has gone; the
`visible?` aggregates above; the page view buffer
(`PageViewTally.Buffer`), which adds up counts this server made itself, has
nobody behind it, and runs an action no API exposes; `DevotionTally.AddOne`,
which asks how many versions a day's count already has and tells the caller
nothing; `Completion.DiscardTest`, which deletes a test's completion in the
transaction that wrote it; and the dev
sign-in in `Plugs.RequireAdmin`, which has no actor yet because signing one
in is the point. Anywhere else, pass the actor. Curation services take
`actor:` or `authorize?:` from their caller and thread it; they never decide
for themselves.

Background jobs are not on that list. An AshOban job runs its action with
no actor and with authorization on, and is let through by a policy on
`AshOban.Checks.AshObanInteraction`, scoped to the actions the job calls
(`Completion`'s `:read` and `:add_place` for the place lookup, and
`:awaiting_place` for its hourly sweep). The check
matches only the private context AshOban's own worker sets, which no
request can set, so a policy on it opens the action to the job and to
nobody else.

`test/lumen_viae/policies_test.exs` checks every row of the table above but
CategoryCard's, for nobody and for an admin, and `test/lumen_viae_web/graphql/authorization_test.exs`
and `test/lumen_viae_web/json_api/authorization_test.exs` check the same
from GraphQL and from `/api/v2`.

### The Accounts domain

`LumenViae.Accounts` holds the console's admins and their session tokens.
They are not Rosary content, so they are their own domain, and the same
entry-point rule holds: nothing outside `lib/lumen_viae/accounts/` names
`Admin` or `Token`. The router is the one exception, because
AshAuthentication's `auth_routes` macro has to name the resource. The
context rules test checks this too.

Sign-in is AshAuthentication's password strategy (email and bcrypt). There
is no registration, no reset email and no magic link, because production
has no mailer. Admins are made and their passwords replaced on the
console's Admins screen, or from a production shell (docs/PROD_ACCESS.md),
which is how the first one is made.

The console's account actions (`Admin`'s `:add`, `:reset_password` and
`:change_password`) each ask for the acting admin's own password again,
checked against the stored hash by `Admin.ConfirmActorPassword`, and count
the attempts: 10 per admin per 15 minutes on each machine, so about 20
across production's two (`LumenViae.Limits.admin_confirmation/1`), right
or wrong. A session cookie is enough to edit content, which is
versioned and can be put back; it must not be enough to plant an admin who
outlives a password reset, or to lock the real ones out. A generated
password is shown once on the screen and never stored in the clear.
Resetting someone else's password closes their open tabs
(`LumenViaeWeb.AdminSockets`); changing your own signs you out too. The
shell's `:create` and `:set_password` stay refused to every actor, and
there is no destroy. Tokens are stored, so signing out
revokes the token, and resetting a password signs that admin out
everywhere. A token lasts 7 days, and an open console page sends its admin
to the login when the token expires (`LumenViaeWeb.UserAuth`'s
`:require_admin` schedules it), so a tab left open does not go on acting
past it. AshAuthentication's own supervisor expunges expired and revoked
tokens from `admin_tokens` every twelve hours. The password hash is read
only by AshAuthentication's sign-in and by `Admin.ConfirmActorPassword`,
each marked by private context no API can send; `Admin.HidePasswordHash`
leaves it out of every other read of admins, AshAdmin's data browser
included, since a field policy cannot cover a private attribute. The signing secret is
`TOKEN_SIGNING_SECRET` if set (at least 32 bytes), and otherwise derived
from `SECRET_KEY_BASE` (`LumenViae.Accounts.Secrets`).

The four `Oauth*` resources and `OauthServer` are how an admin connects
Claude to the MCP server (docs/MCP.md). Their policies admit only
AshAuthentication, which marks its calls with private context no request can
send. The domain sends it in two places, both about ending a connection:
`Accounts.connection_live?/1`, asked on every `/mcp` request, and
`Admin.DisconnectClients`, which ends an admin's connections when their
password is replaced.

### The Console domain

`LumenViae.Console` owns no tables. Its resources are generic actions for
what the console does across records (a set's whole order, bulk changes,
history, imports, recordings, reports), offered as tools at `/mcp` and run as
the admin who asked. It calls `LumenViae.Rosary` and the curation services,
never a resource. `Console.Attention` builds the dashboard's "Needs
attention" rows for the dashboard and for the tool alike.

### Rate limits

A limit on how often something may be done belongs to the action that does
it, so it holds on every surface that reaches the action and a surface added
later cannot forget it. `ash_rate_limiter` puts it there.

The completion limit is the one that lives that way:
`LumenViae.Rosary.Completion.RateLimit` is a change on both of the
resource's create actions (`:record` for the website and REST,
`:record_from_app` for GraphQL and `/api/v2`), so a Rosary recorded over any of them
spends one budget per address. It keys on the caller's address in the action
context (`:client_ip`, which only the server sets, from `ClientIP`) - the whole
address for IPv4, and the **/64** for IPv6, which one subscriber can vary
at will, so keying on the full address gave it a fresh budget on every
request (`LumenViae.Limits.address/1`) - at 20 an hour (`:completions_per_hour`, read from the environment when the action
runs; `LumenViae.Limits` holds the number and the key). With no address in
the context there is nothing to key on, and the completion is allowed.

What the domain returns and each surface says about it:

- The action returns `{:error, %Ash.Error.Forbidden{}}` holding an
  `AshRateLimiter.LimitExceeded` (`LumenViae.Limits.exceeded/1` finds it).
  It is counted before anything else the action does - before the
  transaction, ahead of the set check - so a refused request costs no query
  and a request for a set that does not exist spends the budget like any
  other. A refused request is itself counted.
- REST (`API.FallbackController`) answers `429` with `rate_limited`, in the
  envelope `docs/IOS_API_CONTRACT.md` records. Nothing a shipped build reads
  changed. The response also carries `Retry-After`, in whole seconds, which
  `Plugs.RetryAfter` works out from the clock: the counters are fixed windows
  aligned to it, so the time left is a function of it
  (`LumenViae.Limits.retry_after/1`). An added header, which no build reads.
- GraphQL answers a top-level `rate_limited` error with `data` null, as it
  always has (`Graphql.GuardCompletions`, run after the mutation). AshGraphql
  would have put it in the mutation's own `errors`.
- `/api/v2` answers `429` with `rate_limited`, a JSON:API error (the
  `AshJsonApi.ToJsonApiError` impl in `LumenViae.Limits`), and the same
  `Retry-After` (the router's `before_dispatch` puts `Plugs.RetryAfter` on
  the completion and event routes alone, because the time left is the completion
  window's and a route with another window would be told the wrong time).
- The prayer page ignores the result, as it ignores any other, and still
  sends the reader on.

A crawler is not a rate-limit matter: it is refused on its user agent in
`Plugs.GuardCompletions` and the GraphQL middleware, and in the prayer page,
before the action is called. `/api/v2` has no guard of its own, so
`:record_from_app` also refuses one itself, in `Completion.NotAutomated`,
its first step. Either way a crawler never spends a budget: the limit
counts in a `before_transaction` hook, which an invalid changeset never
reaches.

**Two more budgets work the same way.** Counting a devotion
(`DevotionTally.:count_from_app`) has the same change with its own limit, 120
an hour per address (`Limits.devotion_event/1`), and the same 429 and
`Retry-After`. A page view is counted at most 300 times an hour per address
(`Limits.page_view/1`, asked by `Rosary.count_page_view/2`); past that the
page is served and simply not counted, so nothing is refused.

The counters are Hammer's ETS backend, fixed window, **per machine**.
Production runs two, so each holds its own counters and the real ceiling is
twice the number configured. That is fine for what the limits are for -
stopping a script, not metering - and it is not a precise quota; an exact one
needs a shared store, which AshRateLimiter takes as another backend, not a
smaller number. Hammer keys a window by key and window size, so every limit
has its own key prefix.

**Sign-in is the exception.** `Plugs.ThrottleSignIn` is still a plug in front
of AshAuthentication's route. The per-email budget would move to the
`:sign_in_with_password` action, but the per-address one cannot: AshAuthentication's
dispatcher replaces the Ash context on the way to the strategy, so the action
never sees a trustworthy address, only the socket peer, which behind Caddy is
Caddy. Splitting one throttle across a plug and an action would be worse
than either, so both budgets stay in the plug (the reasoning is in its
moduledoc). It counts on the same `LumenViae.Hammer` table. If AshAuthentication
ever lets a caller put context after its dispatcher, move it.

`Plugs.ThrottleOauth` is the other plug, for a like reason: the endpoints
Claude calls to connect are AshAuthentication's own router.

**Opening a Rosary prayed together** (`LumenViae.Together`) has no action
to put a limit on, since nothing is stored: 30 per address in ten minutes,
on the same Hammer table, asked in the domain where the Rosary is opened.

**A new limit** is a change (create, update, destroy) or a preparation (read)
on the action, built from `AshRateLimiter.BuiltinChanges.rate_limit/1`, with
a key prefix of its own. Do not add a counter next to a surface.

### The three APIs

The JSON API under `/api` is what the iOS app in the wild decodes, with
non-optional Swift properties, so it changes by nothing a shipped build
reads: docs/IOS_API_CONTRACT.md records what each build decodes and
`test/lumen_viae_web/controllers/api/contract_test.exs` pins it. The
controllers and JSON views call the domain exactly as a LiveView does.

GraphQL at `/api/graphql` is generated by AshGraphql from the actions and
calculations the resources declare, with the schema pinned to a committed
snapshot. See docs/GRAPHQL.md for what is exposed and how; this document
does not repeat it.

The versioned JSON:API at `/api/v2` is generated by AshJsonApi from the
same actions: the routes are declared in `LumenViae.Rosary`'s `json_api`
block, each resource lists the fields it shows, and
`LumenViaeWeb.JsonApiRouter` serves them with an OpenAPI document pinned
to `priv/openapi/v2.json`, from which the apps generate their Swift and
Kotlin clients (docs/ANDROID_API.md for the Android app).
It serves what GraphQL serves. See docs/JSON_API.md.

---

## Rules that span resources

Three rules need more than one table, and each is declared once, on the
resource that owns it, as an expression Ash can push into the query. The
old shape, two indexed queries plus a fold in Elixir, was a way of keeping
hand-written joins out of the contexts; a relationship path in an
expression cannot drift the way a join can.

**Visibility.** A meditation set is hidden from the public site and both
APIs when any of its meditations is archived, or when it has no
meditations at all. Archiving one meditation therefore hides every set
containing it, and a set is not public between being created and being
given its first meditation: there is nothing in it to pray, and listing it
would offer a page that cannot open. The admin keeps seeing everything.

```elixir
# LumenViae.Rosary.MeditationSet
calculate :visible?,
          :boolean,
          expr(exists(meditations, true) and not exists(meditations, not is_nil(archived_at)))

read :visible do
  argument :category, :string
  filter expr(visible? and (is_nil(^arg(:category)) or category == ^arg(:category)))
  prepare build(sort: [category: :asc, id: :asc])
end
```

`:visible` is the only read the public surfaces come through, so a hidden
set cannot be listed and answers not-found by id, on the pray page as much
as in either API. The same expression, inverted, gives the admin its list
of hidden sets, and the console says which of the two reasons applies: the
dashboard and the sets list count "hidden by an archived meditation" and
"no meditations yet" separately, each with a filter that lists exactly
those rows.

**Prayer order.** A set's order lives on the join row, not on the
meditations, and a many-to-many cannot be sorted by its join row. So
`set_memberships` is declared with `sort order: :asc`, and a set's
meditations in prayer order are read through it, membership by
membership, and written over `meditations`, which is the field every page
and JSON view reads.

**Byline.** A set's `author` and `source` are its own byline. When they are
blank the byline is derived from the set's meditations, and only when every
one of them agrees: a set of four Emmerich passages and one Liguori gets
nil rather than a name that is true of most of it. `derived_author` and
`derived_source` are calculations that read two list aggregates
(`meditation_authors`, `meditation_sources`), so they cost no query of
their own; `byline_author` and `byline_source` are the explicit value or
else the derivation, which is what every API prints. The derivation is
never written back: a stored guess would be promoted to an explicit
override by the next save and go stale the moment a meditation's
attribution was fixed.

**Reporting** follows the same pattern where it fits. The dashboard's
health questions are read actions on `Meditation` (archived, active and in
no set, reachable but silent, missing a voice), the set and author counts
are aggregates, and a set's completions in a window is a calculation with
arguments; the most-prayed ranking filters, sorts and limits on it in the
query. The headline completion figures are one `Ash.aggregate` with a
filtered count each. The per-day and per-place tallies need GROUP BY,
which Ash does not have, so they are generic actions on `Completion`
(`:daily_counts`, `:place_counts`, and `:report_counts` for the
Completions screen) whose implementations (`completion/daily_counts.ex`,
`completion/place_counts.ex`, `completion/report_counts.ex`) run grouped
Ecto queries over that one table. The Analytics screen's three are the same
kind: `Completion`'s `:form_counts` (`completion/form_counts.ex`),
`DevotionTally`'s `:event_counts` (`devotion_tally/event_counts.ex`) and
`PageViewTally`'s `:view_report` (`page_view_tally/view_report.ex`). That is the one sanctioned Ecto use in
the domain: single-table, behind an action and its policies, never a
join, and the architecture test names the files. The completions table
is the one that grows with traffic, so no console page reads its rows
into Elixir to count them; `Rosary.completion_report/3` names the counted
sets through the domain and reads only the newest 25 rows. Every period
is `Rosary.period/1` (Central calendar days, today included).

**Order is explicit.** Every read an API depends on declares its sort:
sets by category and then creation order (the app builds its filter chips
from first appearance across the list), a set's memberships by their
order, meditations and narrations by id. A read with no sort returns heap
order, which matches insertion order in a test and drifts in production.

---

## Value modules

`LumenViae.Rosary.Categories`, `LumenViae.Rosary.Labels`,
`LumenViae.Rosary.Artwork`, `LumenViae.Rosary.Voices`,
`LumenViae.Rosary.PrayerAudio`, `LumenViae.Rosary.Content`,
`LumenViae.Rosary.Library`, `LumenViae.Rosary.CompletionForms`,
`LumenViae.Rosary.DevotionEvents` and `LumenViae.Rosary.AppVersion` hold
controlled vocabulary, fixed content and the pure
calculations that go with it: no state, no queries, no resource. Any layer
may call them directly, including templates. They are the single source
for their lists, so `Categories.slugs/0` feeds the resources' `one_of`
validations and `Categories.options/0` feeds the form selects from the
same place. `Categories` also holds what the app says about each
category (its names, subtitle, each mystery's label by position, Hail
Marys per decade, whether the Fatima Prayer is said, the Seven Sorrows'
graces) and `mystery_keys/0`, the 27 keys `<category>_<order>` the app
knows, in prayer order. A mystery's own `key` is a calculation on
`Mystery` with the same rule.

`Voices` reads the narration voices from application config rather than a
table (a voice is a deploy, not an edit) and is the one place the audio
bucket's layout is spelled out: `Voices.narration_key/2` turns a voice and a
meditation's audio filename into `voices/<slug>/<filename>`. Which voices
have actually recorded a meditation is data, and lives on the `Narration`
resource.

`Artwork` holds the licence vocabulary, the framing arithmetic, and the
two field lists that matter: five *managed* columns (`image_key`, the
dimensions, `image_updated_at`, `image_variant_widths`) written only by
`LumenViae.Curation.ArtworkUpload` after it has proved the objects are in S3,
and the *editable* columns a curator types. The columns themselves and the
actions that write them, `:record_artwork` for a proved upload,
`:update_artwork_metadata` for what the curator typed and
`:record_artwork_variants` for display variants made later, are
`LumenViae.Rosary.Artwork.Fragment`, a Spark fragment that `MeditationSet`,
`Author`, `Mystery` and `CategoryCard` take, so a set's painting, an
author's portrait, a mystery's painting and a category card's are the same
fourteen columns written through the same doors. Beside each original,
`ArtworkUpload` stores WebP display variants (`LumenViae.Images.Variants`,
libvips through `vix`) and records their widths; the public site draws
from those through `Components.ArtworkPicture`, and the APIs keep serving
the original (docs/MYSTERY_PAINTINGS.md, "Display variants"). A mystery's and a
card's are served by `Artwork.Published`, the publish gate (alt text and a
licence) and the API's artwork shape in one calculation, which a set's
own calculation shares, adding its author's portrait as a fallback. A
category card holds the painting of a category whose card is not one of
its mysteries': the Seven Sorrows' Pieta. The four Rosaries' cards show
their first mystery's painting (`Categories.card_mystery_key/1`). The
console's mystery page carries the artwork panel, and
`/admin/mysteries/cards/:slug` a card's; both pages answer the panel's
events through `LumenViaeWeb.Live.Admin.ArtworkEditing`. The managed
columns are inputs of neither the metadata action nor the ordinary update,
which is what keeps a crafted form post from pointing a set at an
arbitrary S3 key.

`PrayerAudio` is the spoken Rosary: the fixed prayers, one announcement
per mystery and the Scriptural Rosary's verse for every Hail Mary, recorded
once per voice at `voices/<slug>/rosary/<kind>s/<name>-<hash>.mp3`. It is
fixed content rather than data - the prayer wording is `Content`'s (below),
and the verses are the app's own export in
`priv/rosary_audio/scriptural_rosary.json` - so changing it is a deploy and
a `mix lumen_viae.generate_rosary_audio` run. The hash in each key covers
the spoken text and the voice's synthesis settings, so a reworded prayer
gets a new key and nothing already recorded has to be overwritten.
Record first, deploy second: the task reads the catalogue from the
checked-out code and needs no database, so it runs from the branch
before the deploy. The manifest signs keys without checking the bucket,
and a device that cannot fetch a new key keeps saying the old copy it
holds - but one that never had it simply goes without that prayer.
`GET /api/rosary/audio` serves the whole catalogue for one voice as signed
URLs. `PrayerAudio.script/3` is the order a whole Rosary is said in,
expanded from `Content`'s templates (`priv/rosary_content/script.json`,
taken from the app's `SpokenRosaryScript` and, since D1, the server's),
used by the website's "Pray
aloud" and served by `LumenViae.Rosary.RosaryScript` as
`GET /api/v2/rosary-script`; it is pure, so it belongs here too. See docs/SPOKEN_ROSARY.md.
`test/lumen_viae/rosary/spoken_rosary_clips_test.exs` pins every key and
version the production voices are served, so a change that would reword a
clip fails the build.

`Content` holds the Rosary's words, which the server owns and the iOS app
keeps an offline copy of: the files in `priv/rosary_content/`, read when
the module compiles (`@external_resource`), each dated with a top-level
`updated_at`. It checks them as it compiles (a prayer whose English and
Latin have different numbers of lines, an unknown group or a missing date
fails the build, not a request), and fingerprints them (`version/1`).
`PrayerAudio` takes its prayers' English from it, and
`LumenViae.Rosary.RosaryContent`, a resource with no table, serves it as
`GET /api/v2/rosary-content` and GraphQL's `rosaryContent`, beside the
sections that are not files: `schedule`, which it computes from
`LumenViae.LiturgicalCalendar`, `mysteries` (read from the `mysteries`
table, so it is a calculation that queries, under the caller's opts),
`categories` (from `Categories`, with each card's own painting read, and
dated, from `category_cards`) and `verses` (from `PrayerAudio.verses/0`).
`RosaryContent.Current.stamp/2` folds every section into the version and
the date. The files beyond the prayers (`quotes.json`, `milestones.json`,
`reminders.json`, `forms.json`) are the companion sections, checked as
they compile; the `labels` section is code, `LumenViae.Rosary.Labels`'s
vocabulary, display names and kinds, dated in
`LumenViae.Rosary.RosaryContent.Labels` and pinned in its test as the
schedule's rules are. See docs/JSON_API.md, "The content document".

`Library` holds the Prayer Book and the Chant Library the same way: the
two files in `priv/library/`, read and checked as the module compiles
(`Library.Check`: every id once, every id named exists, English and Latin
pairing line for line, a chant's lines in order within its recording,
every chant file with its URL, size and checksum), dated with a top-level
`updated_at` and fingerprinted with `Content.version/1`.
`LumenViae.Rosary.PrayerBook` and `LumenViae.Rosary.ChantLibrary`,
resources with no table, serve them as `GET /api/v2/prayer-book` and
`GET /api/v2/chant-library` (GraphQL `prayerBook`, `chantLibrary`). The
words are edited in `priv/library/`, first taken from the iOS app, until the
Prayer Book's are brought into the database (next); the chant
recordings and score pages are public files in the assets bucket at
content-addressed keys, put there by `mix lumen_viae.upload_chants`
(`LumenViae.Curation.ChantUpload`), which also writes their URLs into
the file. How the apps arrange the words (orders of prayer, paintings,
the chant shelves) stays in the apps. See docs/JSON_API.md, "The Prayer
Book and the Chant Library".

**The Prayer Book in the database.** Its words are rows, edited in the
console: `BookPrayer`, `BookChapter` (a topic), `BookOrder`,
`BookAntiphon` (the four songs to Mary) and `BookNovena`, sharing
`BookEntry.Fragment`. `Rosary.open_prayer_book/1` fills them once from
`priv/library/prayer_book.json`; the button on the console's Prayer Book
page, `mix lumen_viae.open_prayer_book` and
`LumenViae.Release.open_prayer_book/0` all run it. Until then the file is
served. **Afterwards the file is only where the book began, and editing it
changes nothing anyone sees**; a fresh database starts from it.

- `PrayerBook.Book.current/0` is the book as it stands: its one row in
  `library_editions` says the version and date, and the whole is built
  once a version and kept in memory, so a request reads one row.
- Every write to an entry locks that row, reads the whole book back inside
  its transaction and holds it to `Library.Check`'s rules, the ones the
  file is held to when it compiles (`BookEntry.KeepsTheBook`). A book that
  breaks one refuses the write in the check's words. So a prayer cannot be
  deleted while a topic, an order, a novena, another library document or
  the Rosary names it. A record changed since it was read is refused, so one
  admin's save never undoes another's.
- `updated_at` moves with every change of words, a deletion included, and
  only then: the apps compare it before they fetch.
- A novena's words also stand in its twin prayer. `BookNovena.KeepTwin`
  changes both in one write.
- The Spanish (`priv/library/es/prayer_book.json`) and the recordings stay
  files. Spanish shipped in a release is given a date of its own as the
  release starts (`LumenViae.Release.migrate/0`), later than any edit made
  meanwhile. An English word changed leaves both as they were; a section named
  since, or a novena whose days were added to or taken from, reads in
  English until its Spanish is written.
- A key (`sub_tuum`) is the id devices store. No action changes one, and
  topics are neither added nor removed, because the apps and the website
  arrange them by key in their own code.

The website's full score on a chant's page draws those score pages in
the browser, but the bucket sends no CORS headers, so a page cannot read
them there. `GET /chant/scores/:file` (`ChantScoreController`) serves
each one under the bucket's own file name through
`LumenViae.Rosary.fetch_chant_score_page/1` (`Rosary.ChantScore`): only a
page the library names, fetched from the library's URL (the host the
server already writes to), checked against the library's size and
SHA-256, and handed on unchanged with a year's immutable cache. A page
that passed is kept in memory for the life of the machine (an ETS table
by checksum, about 120 pages, some 2 MB), so the bucket is asked for
each once; a failure is never kept. The `ChantScore` hook inflates it
(`DecompressionStream`, raw DEFLATE) and draws its operations as one SVG,
as the iOS app's `ChantScoreDrawing` does on a Canvas.

Add a value module when a list of allowed values is needed in more than one
layer. Do not add one for anything that reads the database.

---

## Services above the domain

`LumenViae.Curation.CsvImport`, `LumenViae.Curation.CsvUpdate`,
`LumenViae.Curation.AudioRegeneration` and
`LumenViae.Curation.ArtworkUpload` orchestrate many domain and
infrastructure calls on the domain's behalf. They sit *outside* the domain
and consume `LumenViae.Rosary` exactly like a LiveView does, which is why
they live in `lib/lumen_viae/curation/` rather than under `rosary/`. Their
dry runs validate through `Rosary.changeset_to_*` and their reports print
errors through `Rosary.error_summary/1`, so a row the import would refuse
is refused in the dry run for the same reason, in the same words.

They are shared entry points, so the admin upload UI, `mix lumen_viae.*`,
and `LumenViae.Release` all drive the same code and behave identically.
None of them calls ElevenLabs itself: each enqueues recording jobs (see
"Background jobs"), and a dry run enqueues nothing.
`CsvImport` and `AudioRegeneration` return `{:ok | :warning | :error,
message}` lists and accept a `:progress` function; `ArtworkUpload` handles
one file at a time and returns `{:ok, fields} | {:error, message}`.

`audio/`, `images/`, `storage/` and `services/` are infrastructure: they
wrap an external API or a file format and know nothing about the domain.
`LumenViae.Services.Geolocation` is one of these: it turns an address into a
city and country through a third-party provider, owns its own cache, and is
switched off by default so no address leaves a development machine.

The Spiritual Reading books' text is fetched the same way, but inside the
Rosary domain, because it is the catalogue's books cut by the catalogue's
rules: `SpiritualReading`'s `:book` action (`Rosary.read_spiritual_book!/2`)
asks `LumenViae.Rosary.SpiritualReading.Gutenberg` (a Req client built as
`Office.DivinumOfficium` is: no retries, short timeouts, the bot
User-Agent, `:req_options` as the test seam, `config :lumen_viae,
:spiritual_reading`; no redirects followed, a 5 MB cap on the body, and
only a `text/plain` answer of at least 50,000 bytes taken for the book, as
iOS takes it) for a book's plain text from Project Gutenberg, cuts it with
`SpiritualReading.Parser` (the iOS app's `LibraryBookParser`, line for
line; text that is not UTF-8 read as Latin-1, as iOS reads it) and holds
the cut in `SpiritualReading.Text`, a supervised ETS table per machine
like `Office.Cache`, with each chapter under its own key so a page copies
out only the chapter it shows. A cold book is downloaded once, in a task
of `Text`'s own `Task.Supervisor` that no LiveView owns, with a 60-second
deadline: every caller waits on it, and a caller going away (a tab
closed) never aborts it. A cut lives a month, an unreachable Gutenberg is
remembered for a minute and an edition that cannot be cut for an hour. In
production the five books are fetched a while after boot, one at a time
(`warm: true` in `config/prod.exs`). The application starts it through
`Rosary.spiritual_reading_text/0`. No table and no migration: the text is
Gutenberg's, fetched again after a deploy.

The books' LibriVox recordings follow the Missal's pattern, inside the
Rosary domain. `SpiritualReading`'s `:recording` action
(`Rosary.read_spiritual_recording!/2`) asks
`LumenViae.Rosary.SpiritualReading.LibriVox` (a Req client: no retries, 5
seconds to connect and 15 to answer, the bot User-Agent, no redirect
followed, a 1 MB cap on the body, `config :lumen_viae, :librivox`,
`:req_options` as the test seam) for a book's track list
(`/api/feed/audiobooks/?id=<id>&extended=1&format=json`, the apps'
address), keeps only the tracks on the Internet Archive (`archive.org`
and its hosts, over https), and lines them up with the chapters cut from
the text with `SpiritualReading.TrackMap` (the iOS app's
`LibraryTrackMap` and `LibraryNumerals`, line for line). The lists are
held by `SpiritualReading.Recording`, a GenServer owning an ETS table and
a `Task.Supervisor`, as `Office.Missal` is: one fetch per book in a task
no LiveView owns, a 15-second deadline (a list stored just before it
stands), at most 2 fetches at once and 12 a minute (`LumenViae.Hammer`;
past either, unavailable with nothing held), and failures held five
minutes for that book, or a minute for every book when LibriVox itself is
failing (unreachable, past the deadline, 5xx). The keys are the
catalogue's four LibriVox numbers, so memory is bounded by the catalogue.
A list lives a month. The tests namespace the table per test
(`Recording.isolate/0`, `:isolate_spiritual_reading_cache`, as
`Office.Cache`). The application starts it through
`Rosary.spiritual_reading_recordings/0`. No table and no migration. The
recording itself streams in the visitor's browser from the Internet
Archive (the `BookPlayer` hook); the site's Content-Security-Policy
(`base-uri` and `frame-ancestors` only) does not limit media.

`PageViewTally.Buffer` is a supervised process that adds up the website's
page views and writes them every ten seconds. It starts after the Repo and
before the endpoint (`Rosary.page_view_buffer/0`), so a stop writes what it
holds while the Repo is still up. The tests never let it write by itself
(`:page_view_flush_interval`); they call `Rosary.flush_page_views/0`.

`LumenViae.Hammer` sits alongside them. It is a supervised ETS counter
(Hammer's) with no domain knowledge, which AshRateLimiter spends through
`LumenViae.Limits.Backend`; see "Rate limits" under the domain.

---

## Background jobs

Work that should not happen on a request, or that must survive a restart,
is an Oban job, stored in the same Postgres database (`oban_jobs`). A job
is defined through AshOban wherever it is an action on a resource: a
`trigger` in the resource's `oban` section names the action, the queue and
the worker module, and the job runs that action like any other caller
would, through the resource's validations and policies. A plain
`Oban.Worker` is for work that is not an action on one record.

Oban Web shows every job at `/admin/jobs`, behind the console's own guard
(`RequireAdmin` and the `:require_admin` hook), like `/admin/data`.

### The jobs there are

| Job | Queue | What enqueues it |
| --- | --- | --- |
| `Completion` `:locate` trigger (`Completion.LocateWorker`), running `:add_place` | `geolocation` | `Completion.Stamp`, once a completion has committed; and the trigger's hourly sweep (`Completion.LocateScheduler`, at :23), for up to 25 placeless completions from the last two days |
| `Curation.Jobs.NarrateMeditation`: one meditation in one voice | `elevenlabs` | `CsvImport` (each new row with an `audio_filename`), `AudioRegeneration` (and `CsvUpdate` through it) |
| `Curation.Jobs.RecordRosaryClip`: one spoken Rosary clip in one voice | `elevenlabs` | `RosaryAudioGeneration`, for each clip not in the bucket |
| `Office.Jobs.WarmCache`: every machine's Office cache, yesterday through two days ahead | `maintenance` | The crontab: at boot, and at 00:07 and 12:07 UTC |

The two recording jobs are plain `Oban.Worker`s, not triggers: a
recording is not an action on one row (a spoken Rosary clip has no row at
all), and the work - ElevenLabs, S3, then the domain - is curation, which
sits above the domain and calls `LumenViae.Rosary` like any other caller.
`LumenViae.Curation.AudioJobs` groups them: it enqueues them in batches
(the batch id is in each job's `meta`), broadcasts each finished job on
PubSub for the admin screens, and lets the mix and release tasks wait on a
batch.

### The crontab, and the Office cache

Oban's cron runs on the leader alone, in UTC (there is no timezone
database). The crontab is Oban's `cron: [crontab: ...]` key, not its
`crontab:` shorthand: AshOban adds each trigger's scheduler to the former
at boot and refuses to start without it. `config/dev.exs` empties the
configured entries, so a laptop never wakes a third party on its own;
AshOban's schedulers still run there, and the only one, the completion
place sweep, finds nothing with geolocation off. Entries sit off the hour.
Run a scheduled job by hand with `mix lumen_viae.jobs run`, or the System
screen's Run now.

`Office.Jobs.WarmCache` exists because the Office cache is an ETS table on
each machine and a deploy empties it. It asks every node in the cluster,
itself included (`:erpc.multicall/5`, four minutes each), to fetch the
hours and months it lacks for yesterday through two days ahead in UTC,
which covers "today" for every time zone an iPhone can be set to: 32 hours
and a month or two, about 800 KB of ETS per machine on a cold cache. The
cache keeps an entry for 30 days and sweeps every 12 hours; it has no
size cap, so warming alone holds it near 6 MB per machine. A node that
does not answer in time is reported, not waited on.

Between warmings, a key missing from the cache is fetched once however
many requests want it at the same moment: `Office.Cache.fetch_or_load/2`
lets the first caller load it and has the rest wait for that answer
(`Office.Cache`'s moduledoc has the timeouts).

The engine is its own container beside the app (`deploy/vm/compose.yml`),
and a run two or three times a day keeps its cache warm. A machine stops at its first failed
fetch (`Office.warm/1` counts the rest as skipped), so a dead engine is
asked once per machine, not thirty-odd times; the job then logs one line
naming every machine's result and fails, for Oban to try again 15 and 30
minutes later, three attempts in all. Failures are never cached, so the
requests in between fetch on demand exactly as they did before the job
existed.

### Paying ElevenLabs once

A recording costs money, and a job can be retried, enqueued twice, or
rescued after a crash, so every recording goes through
`LumenViae.Audio.Recording`, which checks the S3 key before it spends
anything:

- Each upload stores, in the object's metadata, the job that made it and a
  fingerprint of exactly what was sent (text, voice, model, settings).
- A retry of the same job finds its own upload (its job id *and* the
  same fingerprint; job ids are unique only within one database) and goes
  straight to the bookkeeping. A duplicate enqueue is refused while a job for the same key
  waits or runs (Oban uniqueness on the key), and one enqueued later finds
  a matching fingerprint and stops. A spoken Rosary key carries a hash of
  its words, so any object there counts.
- `LumenViae.Audio.ElevenLabs` sorts its failures. A refused connection,
  a 429 or a 5xx produced no audio and is retried, five attempts, with
  backoff from 30 seconds. A timeout, a dropped connection or an empty 200
  may have been charged for, so the job is cancelled with the reason and
  never retried on its own. So is audio that came back and could not be
  uploaded, after the upload itself has been retried in place.
- `force` records a second take of a clip that is already right, and still
  stops on its own upload, so even a forced job pays once. A forced job
  enqueued while one for the same meditation and key waits is folded into
  that one, so no second take happens until the first has finished.
- One key belongs to one meditation. An enqueue that meets a job already
  holding the key for a *different* meditation is refused
  (`{:error, {:queued_for_another, job}}`) rather than folded into it,
  which would record the other meditation's words and leave this one
  silent. A meditation keeps the filename it was imported with in
  `narration_filename` (private; no API shows it) until a recording sets
  `audio_url`, so a meditation whose every voice failed can still be
  recorded, and the import's preview counts both, and any filename a
  queued narration job holds, as taken.
- Recordings made before this have no metadata. A meditation narration's
  key names a file, not its words, so without a fingerprint nothing says
  the object matches. A plain regeneration re-records such an object once
  (as regeneration always did) and the new upload carries a fingerprint;
  `regenerate_audio --only-missing`, which exists to fill gaps, counts any
  object at the key as recorded (`keep_existing`). Spoken Rosary keys hash
  their words, so their old objects always count.

A recording killed mid-request - a deploy, an out-of-memory restart - is
the whole 10 to 120 seconds of the request, and ElevenLabs may bill it.
Two things cover it. A deploy lets running jobs finish (140 seconds of
`shutdown_grace_period` inside Docker's 150-second `stop_grace_period`). And a job
the lifeline frees after a kill has no error for that attempt, so its next
attempt can tell (`Audio.Recording.orphaned?/1`); unless its own upload is
already at the key, it is cancelled with "previous attempt was killed
mid-request and may be billed" instead of paying again. A person then
checks the key and runs it again if it is missing.

### Release tasks and mix tasks

`bin/lumen_viae eval` starts the release without the application, so a
release task has no Oban to run jobs. It starts one that only inserts
(`AudioJobs.start_inserter/0`: no queues, no plugins, never leader),
enqueues, and lets the running app record; then it reads the batch from the
jobs table every five seconds until it is done (`wait: false` skips that).
Nothing it waits on is in its own process, so it works the same run
detached. A mix task starts the app, so its own node runs the queue, with
the limit raised to `--concurrency` for that node, and waits.

Name every worker module explicitly (`worker_module_name`). The module
name is what Oban stores in each job row, so renaming it strands every job
already queued under the old name.

### What goes in a job's arguments

Job arguments are written to the database and shown in Oban Web, so they
obey the same rules as any column: nothing goes in them that could not be
stored on a row. The place lookup is the case that decides the design. The
full address may never be written down, so it cannot travel in the job;
the job carries the completion's id and nothing else, and the lookup is
keyed by the truncated `ip_prefix` already on the row. Geolocation data is
kept by network block, and a /24 or a /48 is the finest block a provider
places, so nothing is lost by it, and the provider now sees no more of an
address than the database does.

### Sized for a small database

Production's database is one Postgres container sharing a 1GB Droplet with
the app (`deploy/vm/`), and the app's pool is five
connections. Oban's defaults assume a database with room to spare, so each
standing cost is set deliberately (`config/config.exs`):

- **One queue per third party, sized to what it allows.** Both queues run
  one job at a time per machine. A queue's limit is per node, and
  production runs one machine, so each is one at once in production (two
  for the minute of a bluegreen deploy, when the old and new machines
  overlap). For `geolocation` that is well inside ipapi.co's rate. For
  `elevenlabs`, ElevenLabs counts concurrent requests across the account,
  so it is at most two at once against an account that has run three.
  `ELEVENLABS_CONCURRENCY` raises it in production without a code change,
  and a 429 from going over is retried, not paid for. A queue's concurrency
  is also the most connections its jobs can hold at once, and no job holds
  one across its HTTP call.
- **The PG notifier, not the Postgres one.** `Oban.Notifiers.Postgres`
  holds a dedicated connection open outside the pool for LISTEN/NOTIFY,
  and every notification - including Oban Web's gossip, several a second -
  becomes a `pg_notify`. `Oban.Notifiers.PG` passes them between BEAM
  processes instead. It reaches other machines only if they are clustered
  (`DNS_CLUSTER_QUERY`); unclustered, each machine still wakes its own
  queues and the stager covers the rest.
- **Staging every five seconds.** The leader's stager makes due retries
  and scheduled jobs available, and tells queues what is waiting: two small
  indexed queries a tick. Oban's default is every second; a new job does
  not wait for staging, because inserting it wakes its queue, so only
  retries and jobs inserted inside a transaction wait the up-to-five
  seconds.
- **The database peer.** Leadership is one upsert on the unlogged
  `oban_peers` table every 15 to 30 seconds. `Oban.Peers.Global` would save
  it, but unclustered machines would each elect themselves, and two
  lifelines could rescue each other's running jobs.
- **Pruner: a week, every five minutes.** Completed, cancelled and
  discarded jobs are deleted after seven days, which is the history Oban
  Web can show. The table stays at a few thousand rows.
- **Shutdown: 140 seconds of grace, inside Docker's 150.** At SIGTERM Oban
  stops taking jobs and gives the running ones 140 seconds
  (`shutdown_grace_period`), inside the 150 Docker waits before killing the
  app container (`stop_grace_period` in `deploy/vm/compose.yml`). An ElevenLabs request takes 10
  to 120 seconds and may be billed even if the machine dies before the
  answer arrives, so a deploy has to let it finish. One that is killed
  anyway (an out-of-memory restart) is recognised on its next attempt and
  cancelled rather than paid for again; see "Paying ElevenLabs once".
- **`maintenance`, one at a time.** The queue for the app's own upkeep:
  nothing on it calls a paid service and none of it is urgent, so it never
  holds more than one connection per machine.
- **Reindexing weekly, not nightly.** Oban's reindexer rebuilds
  `oban_jobs_args_index` and `oban_jobs_meta_index`, the two GIN indexes,
  with `REINDEX ... CONCURRENTLY` at 04:17 UTC on Sundays
  (`reindexer: [schedule: ...]`). Concurrently means no lock that blocks an
  insert or a fetch; on a table the pruner keeps to a few thousand rows the
  rebuild is a fraction of a second and a few megabytes of temporary
  space. The default is nightly, which is more than a table this small
  bloats.
- **One log line per job event.** `Oban.Telemetry.attach_default_logger/1`
  (in `LumenViae.Application`) logs each job's start, finish, failure or
  cancellation, with its worker, queue, attempt, timings and arguments, so
  `journalctl -t lv-app` on the Droplet says what the queues did. Job
  events only: the plugins'
  (the pruner every five minutes, the cron every minute) would bury them.
- **Lifeline: 30 minutes, every five.** A job left `executing` by a crash
  or a deploy is rescued after half an hour, far longer than any job runs
  (a recording times out after five minutes), so a slow job is never
  rescued while it is still running and run twice.
- **Oban Web's metrics.** Its reporter counts jobs by state on the leader,
  by default every second whether or not anybody is looking, and creates
  an estimating SQL function the first time it runs. It counts every 15
  seconds here, and exactly (the pruned table is small enough), so the
  function is never created. The dashboard itself refreshes every five
  seconds rather than every second (`LumenViaeWeb.ObanResolver`).

The tables come from `Oban.Migration`, pinned to version 14, in a
hand-written migration: they are not Ash resources, so `mix ash.codegen`
cannot generate them. Version 14 is the current one in Oban 2.24, so
nothing is migrated twice. Its index set is Oban's own and is left as it
is: one compound btree on `(state, queue, priority, scheduled_at, id)`,
which every fetch, stage and count reads; `(state, cancelled_at)` and
`(state, discarded_at)`, which the pruner deletes by; and GIN indexes on
`args` and `meta`, which uniqueness checks and Oban Web's search use. The
GIN indexes are the only ones that cost anything on a write, and on a
table the pruner keeps to a few thousand rows that cost is negligible.

Tests run Oban in `testing: :manual`: jobs are inserted and nothing runs
until a test drains the queue (`Oban.drain_queue/1`), which runs the job in
the test's own process, inside its sandbox.

---

## The Office domain

`LumenViae.Office` is the codebase's second domain: the pre-Vatican II
Divine Office, served through both APIs. It sits in `lib/lumen_viae/office/`
as a sibling of `rosary/`, follows the same entry-point rule - nothing
outside `lib/lumen_viae/office/` names its internal modules - and owns
**no tables**. That last point is structural, not incidental: the domain's
data source is the open-source Divinum Officium engine (MIT,
github.com/DivinumOfficium/divinum-officium), whose rubrical logic nobody
should reimplement, and whose answers are immutable per date, so a cache
is all the persistence the domain needs.

It is an `Ash.Domain` too, so that GraphQL can reach it:
`LumenViae.Office.Breviary` is a resource with no data layer whose generic
actions call the same fetch functions the REST controller calls, so the
two APIs share one validation, one engine client and one cache.

```
lib/lumen_viae/office.ex          the domain: fetch_hour, fetch_day,
                                  fetch_calendar, vocabulary; validates the
                                  web layer's raw params itself
lib/lumen_viae/office/
├── breviary.ex                   the table-less resource GraphQL reads through
├── versions.ex                   value module: version/hour/language slugs
│                                 and their engine spellings - never inline
│                                 these lists
├── divinum_officium.ex           Req client; base_url swappable through
│                                 config :lumen_viae, :office (self-hosted
│                                 engine = one env var, no code change)
├── parser.ex                     the engine's HTML into sections of plain
│                                 text lines, Latin and translation
├── cache.ex                      supervised ETS, month TTL, same recipe as
│                                 the geolocation cache
├── missale_meum.ex               Req client for the 1962 Missal (Missale
│                                 Meum); no redirects, a 2 MB cap
├── missal.ex                     the website's Daily Missal: reads the
│                                 JSON, owns the fetches (a GenServer with
│                                 its own Task.Supervisor), caches, holds
│                                 failures
└── jobs/warm_cache.ex            fills every machine's cache with the days
                                  about to be asked for, on a schedule
```

The website's Hours of Prayer (`live/hours/`, see the web layer) calls
the same public functions, never a module beneath them, so its pages
share the APIs' validation, engine client and cache; `Office.serves?/1`
lets a page answer 404 for a date outside the engine's years before
asking it anything.

The website's Daily Missal (`live/missal/`) reads the 1962 Missal through
the same domain: `fetch_mass/1`, `fetch_missal_calendar/1` and
`fetch_order_of_mass/0` (`Office.Missal`). The apps call Missale Meum
themselves; the website's server calls it instead, so a visitor's browser
never calls a third party, and none of it is an API route. A miss is
fetched in a task under `Office.MissalTasks`, owned by the `Office.Missal`
process rather than the page that asked, so a closed tab never aborts a
shared fetch, and concurrent misses wait for one fetch; the task stores
the answer in `Office.Cache` (a month; an hour for a date more than six
weeks off) or holds the failure (five minutes for the key; one minute for
every key only when Missale Meum itself fails: unreachable, past the
20-second deadline, or a 5xx). At most 4 fetches run at once and 60 start
a minute (`LumenViae.Hammer`); past that a page is told the Missal is
unavailable, with nothing held.
Anything that is not the JSON the Missal reads (a block page, a redirect,
a body past 2 MB) is a failure. See docs/PUBLIC_SITE.md, "The Daily
Missal".

The REST surface is `LumenViaeWeb.API.OfficeController` + `OfficeJSON`
under the existing unversioned `/api` scope, with `office_unavailable` in
the fallback controller for upstream trouble. See `docs/OFFICE_API.md`
for the endpoint reference and docs/GRAPHQL.md for the queries.

---

## Praying together

`LumenViae.Together` is the live Rosary the iPhone app shares: one phone
leads and the others follow. It is not an Ash domain, because it keeps no
data: each Rosary is a process (`Together.Room`) under a dynamic supervisor,
found by its code in a registry, and gone when it ends or on a deploy.
`Together.Shape` checks every field a host sends. The phones reach it
through `LumenViaeWeb.TogetherSocket` and `TogetherChannel` at
`/together/websocket`, the only channel the app has besides LiveView's.
Nothing about it is logged. The messages, and what an installed app depends
on, are in [PRAY_TOGETHER.md](PRAY_TOGETHER.md).

## The Ops domain

`LumenViae.Ops` is the app looking at itself, for whoever looks after it:
the console's System screen (`/admin/system`), `GET /healthz`,
`mix lumen_viae.doctor`, `mix lumen_viae.jobs` and the job functions in
`LumenViae.Release`. Like the Office, it owns no tables, and what it reads
is not Rosary data: Postgres's catalogs and statistics views
(`Ops.Database`), Oban's jobs table (`Ops.Jobs`), the VM (`Ops.Runtime`)
and the third parties (`Ops.Probes`). So `lib/lumen_viae/ops/` may use the
Repo and `Ecto.Query`, and the architecture test exempts it as it exempts
the Office.

**Reads are functions, acts are actions.** Looking changes nothing, so the
reads are plain functions on the domain. The two things the console can
do - run one of the crontab's workers now, and empty every machine's Office
cache - are generic actions on `Ops.Maintenance`, a resource with no table,
called through the domain's code interface with the admin as actor. Its
policy lets an admin and nobody else; it has no GraphQL or JSON:API door.
"Run now" accepts only a worker the crontab names, so it can bring the
schedule forward and never invent a job. The release and mix tasks call the
same actions as the operator (`authorize?: false`).

**The crontab is written once and stored twice** in `config/config.exs`:
as Oban's `cron: [crontab: ...]`, which Oban runs, and as `:scheduled_jobs`,
which `Ops.Jobs.schedule/1` reads, together with the AshOban trigger
schedulers it finds on the resources (`Ops.Jobs.trigger_schedulers/0`).
Development empties the first and keeps the second, so the System screen
still lists the whole schedule on a laptop and marks what is not run
there. "Run here" is read from the running Oban's Cron plugin, not the
config.

**The probes never block a page.** Each runs in a task with a five-second
timeout, and the System screen starts them after mount. The S3 probe HEADs
a key that does not exist: production's credentials have no
`s3:ListBucket`, so S3 answers 403 rather than 404, and either answer means
the bucket was reached with credentials it accepted. The Office probe
(`Office.ping/0`) fetches this month's calendar past the cache, and wakes a
suspended engine. Geolocation and ElevenLabs are reported from their
configuration, because the only questions they answer cost a lookup or a
character.

**`GET /healthz`** answers `{"status", "version", "commit", "db"}` (`commit`
is the deployed git commit, set by the CI deploy), 200 when a
`SELECT 1` comes back within a second and 503 when it does not. It is
public, so it says nothing else: no node, no environment, no counts. It sits
at the root, not under `/api`, whose v1 is a contract with installed iOS
builds, and out of the request log (`LumenViaeWeb.RequestLog`) unless it
fails, which a monitor asking every few seconds would fill.

**`GET /ops/status`** (`LumenViae.Ops.status/0`) is the deeper look: the
checks the System screen probes, the job queues and the recent failures,
for whoever holds `OPS_STATUS_TOKEN`, and a 404 for everybody else. Every
request is one structured log line (`LumenViaeWeb.RequestLog`) and every
failed job attempt an error line (`LumenViae.Ops.JobLog`). What to read
after a deploy is docs/DEPLOY_WATCH.md.

---

## The web layer

```
lib/lumen_viae_web/
├── components/          shared function components
├── controllers/api/     JSON API for the iOS app
├── controllers/         also the site's few non-page answers (security.txt, apple-app-site-association, the invitation to pray, a chant's score pages)
├── live/                LiveViews, grouped by domain area
├── plugs/               canonical host, admin authentication
└── router.ex
```

LiveViews are grouped by **area of the site**, not by resource:

| Directory | Contents |
| --- | --- |
| `live/home/` | the home page, the daily hub: today's mysteries on either schedule, the sets for them, the Rosary without a set, a card per category (`category_card/`) and Today's Prayer (`todays_prayer/`, the app's Consecration, hour's order and Hours rows, from the browser's plan and clock); and the iPhone app's page (`app/`, its screenshots drawn by `app/phone_screen.ex`) |
| `live/mysteries/` | public: the mysteries in Scripture (`scripture.ex`, its sections in `_partials/`) and the category page (`category_list/`). Admin: mystery CRUD and a category card's painting (`card/`) |
| `live/pray/` | the prayer page: see [The prayer page](#the-prayer-page) |
| `live/consecration/` | the 33-day Consecration, as the app's Consecration tab: the introduction, the feast chooser and the waiting page (`index/`, with `intro/`, `chooser/` and `scheduled/`), a day's page and its steps (`day/`, with `overview/`, `flow/` and `journey/`) and the Act made (`act/`). `days.ex` is the Consecration as the pages read it (a day's steps, its words, the phases' tints, the chant a prayer is sung to, over `Rosary.get_consecration!/1`), `plan.ex` the reader's plan and the app's date arithmetic, `state.ex` the plan the `ConsecrationPlan` hook hands the page, `parts.ex` the pieces the pages share; all are presentation and never query. The plan lives in the browser's `localStorage` alone. Their CSS is the `cons-*` classes, with the Prayer Book's `pray-along__*` for a day's steps |
| `live/prayers/` | the Prayer Book, as the app's Prayers tab: the shelves, the shortcuts, Now and the search (`index/`, with `shelves/` and `search/`), a chapter (`chapter/`), an order of prayer (`order/`) and praying it in silence (`order/pray/`), and a prayer (`prayer/`, its words drawn by `prayer/text/`). `book.ex` is the book as the pages read it (the app's shelves, the five parts, second names, paintings and search ranking, over `Rosary.get_prayer_book!/1`), `orders.ex` the orders of prayer as the app reads them (the hour's order, Eastertide, the closing song to Mary, their paintings and search), `prayer_text.ex` the text's grammar and `painting.ex` a painting drawn about its subject; all are presentation and never query. Their CSS is the `book-*` and `prayers-*` classes, apart from the Rosary page's `.prayer-text` |
| `live/chants/` | the Chant Library, as the app's Chant tab: the tab (`index/`), a section's shelf or the Mass of the Angels' (`section/`), Sets of Chants (`sets/`), a sung set (`set/`) and a chant (`chant/`). `occasions.ex` is the sung sets' rules (tonight's song to Mary, the order unrolled, the rows and the queue the player reads). `library.ex` is the library as the pages read it (the songs to Mary, the sections' names, the paintings, numbered shelves, the rows' second lines and the search, over `Rosary.get_chant_library!/1`) and `parts.ex` the rows, cards and play discs the pages share; both are presentation and never query. The recordings play through the site's one chant player, `assets/js/chant_session.js` (the root layout's `<audio id="site-chant-audio">`, so a chant sings on across live navigation), which the pages' `ChantPlayer` hook drives and the mini player at the foot of the site (`Components.ChantMiniPlayer`, `assets/js/chant_mini_player.js`) shows; a page with a transport of its own or a prayer under way keeps the mini player off with `data-hides-chant-player`; a Consecration day's chant is a guest with its own `<audio>` (`ChantGuest` hook); a chant's full score (`?score=full`, over its page) is drawn by the `ChantScore` hook from `/chant/scores/:file`. Their CSS is the `chant-*` classes |
| `live/hours/` | Hours of Prayer, the Divine Office as the app's: the landing for today or another day (`index/`), an hour read (`hour/`, a section drawn by `hour/section/`) and the month's calendar (`calendar/`). `canonical_hours.ex` is the eight hours as the app names and orders them (plain names, clock times, paintings) with the pages' dates and paths, `day_rank.ex` a day's class in plain words, `office_text.ex` an hour's sections set for a language; all are presentation and fetch nothing. The pages reach the Office only through `LumenViae.Office`'s public functions, after they connect (`start_async`). Their CSS is the `hours-*` classes and the Prayer Book's `book-*` reading classes; the rail is the `OfficeRail` hook |
| `live/missal/` | The Daily Missal, the 1962 Mass as the app's: a day's Mass for today or another day (`index/`), the Order of Mass (`ordo/`) and the month's calendar by vestment colour (`calendar/`). `days.ex` is the dates, paths, vestment colours and plain classes, `ordinary.ex` the day's Mass with the Order of Mass's prayers let into their places (the Whole Mass, iOS's `MissalOrderData`), `missal_text.ex` a day's or the Order of Mass's sections set for a language (plain names, posture, the propers' diamond, citations, rubrics), `section.ex` one part drawn; all are presentation and fetch nothing. The pages reach the Missal only through `LumenViae.Office`'s public functions, after they connect (`start_async`), and share Hours of Prayer's parts rail (`hours/parts_rail.ex`, the `OfficeRail` hook) and month grid. Their own CSS is the `missal-*` classes |
| `live/true_devotion/` | True Devotion, St. Louis de Montfort's book, as the app's reader: the title page (`index/`, the binding drawn by `cover/`) and a chapter read in place (`chapter/`). `book.ex` is the book as the pages read it (the contents' order, the short part names, a chapter's numbered paragraphs and versal, the shared citation, over `Rosary.get_true_devotion!/1`); presentation only, it never queries. The reader's place, the chapters read and the bookmarks are the browser's, kept by the `TrueDevotionPlace` hook, never sent. Their CSS is the `td-*` classes |
| `live/explore/` | Explore, as the app's: the page (`index/`), its directory at rest (`index/browse/`) and what the search found (`index/results/`). `search.ex` is the one search as the app's `AppSearch` runs it (the mysteries, the site's doors and the sets found here, the Prayer Book and the chants by the `prayers/` and `chants/` searches, the best match and the sections' order); presentation only, it never queries. Their CSS is the `explore-*` classes |
| `live/spiritual_reading/` | Spiritual Reading, the app's shelf of public-domain books: the shelf (`index/`), a book's page (`book/`) and a chapter read in place (`chapter/`), the covers drawn by `cover.ex` and the loading and unavailable states by `states.ex`. `shelf.ex` is the shelf as the pages read it (the runs under parts, a row's numeral and title, the short place on Continue, the kicker, the footnote markers, over `Rosary.get_spiritual_reading!/1` and `Rosary.read_spiritual_book!/2`); presentation only. A book the server does not hold yet is fetched after the page connects (`start_async`). The place and the chapters read are the browser's, kept by the `SpiritualReadingPlace` hook, never sent. The LibriVox recording (`Rosary.read_spiritual_recording!/2`) is drawn by `player.ex` (the mini player and the player) with Hear this read on a chapter and the listen chips on a book's rows, and played by the `BookPlayer` hook in the browser; where the voice stopped and the speed are the browser's. Their CSS is the `sr-*` and `bp-*` classes over True Devotion's `td-*` |
| `live/privacy_policy/` | the privacy policy the App Store listing links to |
| `live/meditations/` | admin CRUD for meditations and sets |
| `live/admin/` | admin dashboard, login, CSV import, spoken Rosary coverage, system, admins, completions, analytics; `period.ex` is the periods the last two share |

The public site is the Rosary, the Consecration, the Prayer Book, the
Chant Library, Hours of Prayer, the Daily Missal, True Devotion, Explore
and Spiritual Reading: home, the mysteries, their sets and the prayer
page, the Consecration's three pages, the Prayer Book's five, the Chant
Library's five, the Hours' four, the Missal's four, True Devotion's two,
Explore and Spiritual Reading's three, with the iPhone app's page and the
privacy policy beside them, thirty-four routes in all
(`docs/PUBLIC_SITE.md` lists them, the links' parameters and where each
setting is kept). Pages retired from it (the
dashboard, How to Pray, True Devotion's summary page, St. Carlo, Feedback)
are in `archive/`, outside the build; each old path answers a
`301` to `/` through `LumenViaeWeb.RedirectController`, except
`/true-devotion`, which opens the book now, and
`archive/README.md` says how to bring one back. Archived pages are not
maintained: do not update them when a shared component changes.

The category page is the model for a public page with sub-components, each
in its own directory beside the LiveView:

```
live/mysteries/category_list/
├── category_list.ex             LumenViaeWeb.Live.Mysteries.CategoryList
├── category_list.html.heex
├── filtering.ex                 filters the shelf of sets (presentation only)
├── pray_links.ex                the "Your Rosary Today" choices, and the links that carry them
├── header/header.ex             LumenViaeWeb.Live.Mysteries.CategoryList.Header
├── choices/choices.ex           ...Choices
├── ways_to_pray/ways_to_pray.ex ...WaysToPray
└── shelf/shelf.ex               ...Shelf
```

### Module names match file paths

- `LumenViaeWeb.Live.Meditations.Sets.List` is
  `live/meditations/sets/list/list.ex`
- `LumenViaeWeb.Live.Mysteries.CategoryList` is
  `live/mysteries/category_list/category_list.ex`

A LiveView with sub-components gets a directory per component:

```
live/meditations/list/
├── list.ex                      the LiveView
├── list.html.heex               its template
├── row/row.ex                   LumenViaeWeb.Live.Meditations.List.Row
└── filters_panel/filters_panel.ex
```

### View-model helpers

Filtering and sorting an already-loaded admin list is presentation, not
domain, so it lives next to the LiveView:
`LumenViaeWeb.Live.Meditations.Filtering` and
`LumenViaeWeb.Live.Meditations.Sets.Filtering`. They take a list of records
and a map of filters from the URL query string and return a narrowed list.
They never query.

The dividing line: "which meditations match these filter controls" is
presentation; "how many meditations should a Seven Sorrows set have" is
domain, and lives in `LumenViae.Rosary`.

---

## The prayer page

`LumenViaeWeb.Live.Pray.Index` prays the whole Rosary, from the Sign of the
Cross to the last Amen, bead by bead. Two routes reach it, and both mount
the same LiveView:

- `/meditation-sets/:set_id/pray` prays a set, with its meditations or as the
  Scriptural Rosary. A set that is missing or hidden is a 404.
- `/mysteries/:category/pray` prays a category without a set, as the
  Scriptural Rosary or with "No meditation" (`form=holy`).

The reader counts on their own rosary (`count=beads`, a decade a page) or on
the screen (`count=screen`, a bead a screen).

### The modules

```
live/pray/
├── index.ex, index.html.heex   the LiveView: mounts, events, completion
├── params.ex                   Params: the URL, read and written
├── sequence.ex                 Sequence: the order of prayers, pages and screens
├── page_view/page_view.ex      PageView: counting on a rosary, a page at a time
├── bead_screen/bead_screen.ex  BeadScreen: counting on the screen, a bead at a time
├── strand/strand.ex            Strand: the pill that names the part, the Go to list, and the bead strand
├── prayer_text/prayer_text.ex  PrayerText: a prayer, a verse, an announcement, a meditation
├── controls/controls.ex        Controls: Back and Next, the READ, VOICE, TEXT and MORE row and its sheets, the aloud controls, the resume offer
└── completion/completion.ex    Completion: the Amen, the streak and the milestones
```

Apart from `Index`, each is a function component under
`LumenViaeWeb.Live.Pray`. The LiveView owns the state and passes it down.

**`Sequence`** builds the Rosary as a list of pages: the opening prayers, one
page per decade, the closing prayers. A page is a list of screens, one per
bead counted on the screen. It is built from the same script the spoken
Rosary plays (`LumenViae.Rosary.PrayerAudio.script/3`), so what is read and
what is heard are one order. It is presentation only: it reads the value
modules and the records the LiveView already loaded, and never queries.

**`Params`** is the URL contract. Everything the reader chose rides in the
query string, and a default is left out:

| Parameter | Values |
| --- | --- |
| `mystery` | `opening`, a decade number from `0`, or `closing` |
| `step` | the bead on that page, used with `count=screen` |
| `form` | a set: `meditation` (default) or `scriptural`. A category: `scriptural` (default) or `holy` |
| `count` | `beads` (default) or `screen` |
| `aloud` | `true` |
| `voice` | a narration voice's slug |

Change the contract in `Params` and in `docs/PUBLIC_SITE.md` together.
Links made before the page worked on phones carry `mobile`, which is
accepted and ignored.

### What the browser keeps

Nothing about a visitor is stored on the server. The page's hooks keep a few
things in `localStorage`, under these keys:

| Key | Holds | Hook |
| --- | --- | --- |
| `lumenviae:rosary-choices` | the category page's "Your Rosary Today" choices | `RosaryChoices` |
| `lv:schedule` | traditional or modern weekly schedule, on the home page | `MysterySchedule` |
| `lv:pray:<key>:<form>` | the place in a Rosary, `{mystery, step, count, at}`, for "Continue where you left off". `<key>` is `set:<id>` or `mysteries:<category>` | `PrayerMemory` |
| `lv:pray:extras` | the closing prayers chosen | `PrayerMemory` |
| `lv:pray:language` | the prayers' language, English or Latin | `PrayerMemory` |
| `lv:pray:text-size` | the text size | `PrayerSurface` |
| `lv:pray:streak` | the days in a row | `PrayerStreak` |
| `lv:pray:swipe-hint-seen` | that the swipe hint has been shown | `SwipeHint` |

A hook that cannot read or write storage leaves the page on its defaults.
The hooks are in `assets/js/hooks/`; `PrayerSurface` also turns the keys and
swipes into moves through the Rosary.

### Completions

A completion is recorded only when the reader presses Complete, on a set's
page or on a category's own (`/mysteries/:category/pray`), whose completion
has a form and a category in place of a set; see
`docs/COMPLETION_ANALYTICS.md`.

### Checking a public page in a browser

`scripts/e2e/` holds a Playwright smoke test of the public site at a phone
and a desktop width: the pages load, each has an `h1`, nothing logs a
console error or scrolls sideways, a Pray link leads to a prayer page that
answers ArrowRight, and the archived paths redirect to `/`. It is not part
of CI, so run it against your own server and a copy of the dev database
before handing in a change to a public page. `docs/PUBLIC_SITE.md` has the
steps.

---

## Components

Everything in this codebase is a **function component**. There are currently
no live components; if you reach for one, first check whether the parent
LiveView can own the state and pass it down, which is what every interactive
page here does today.

Shared components live in `components/`. Four of them are imported into
every template by `html_helpers/0` in `lib/lumen_viae_web.ex`, so they are
called bare (`<.nav />`); the rest are called by their full module name.

| Module | Purpose | Imported? |
| --- | --- | --- |
| `LumenViaeWeb.CoreComponents` | inputs, buttons, flash, modal, table | yes |
| `Components.Nav` | site navigation | yes |
| `Components.AudioPlayer` | meditation narration player | yes |
| `Components.Admin` | admin page chrome | yes |
| `Components.Footer` | site footer | no, used by the layout |
| `Components.MeditationFilters` | shared filter controls | no, called fully qualified |
| `Components.ArtworkSection` | artwork upload, framing and provenance | no, called fully qualified |
| `Components.History` | the History panel on the console's edit pages | no, called fully qualified |
| `Components.ArtworkPicture` | an uploaded painting on the public site, from its WebP variants | no, called fully qualified |
| `Components.MysteryPainting` | the app's painting for a mystery, a category's card or a painting named by its asset name (the Prayers and Chant pages'), from `priv/static/images/paintings/manifest.json`; an uploaded painting wins | no, called fully qualified |
| `Components.WoodcutPlate` | a public-domain woodcut or engraving for one mystery, from `priv/static/images/woodcuts/manifest.json`; no longer shown on any page or preview | no, imported where used |
| `Components.MetaTags` | the description, canonical link, link previews and structured data a page put in `LumenViaeWeb.PageMeta` | no, used by the root layout |
| `Components.ChantMiniPlayer` | what the Chant Library is singing, at the foot of every public page, with the site's one chant `<audio>`; filled in by `assets/js/chant_mini_player.js` | no, used by the root layout |
| `Components.SiteTags` | Cloudflare Web Analytics, and the consent banner Google Analytics and Microsoft Clarity wait behind; run by `assets/js/site_tags.js`. Public pages only. See "Analytics tags" in `docs/PUBLIC_SITE.md` | no, used by the root layout |
| `LumenViaeWeb.Layouts` | root and app layouts | aliased |

The flash has two looks: the console's by default, and the public site's
with `<Layouts.flash_group flash={@flash} variant={:public} />`, rendered
inside a public LiveView's own template. The root layout owns the page's
only `<main id="main-content">`, so a page template never renders
another.

If you add a component that most pages will use, add it to
`html_helpers/0`. Otherwise leave it fully qualified at the call site -
that keeps the global namespace small and the dependency visible.

Page-specific components live with their page and are declared with
`attr/3` so the compiler checks their call sites:

```elixir
defmodule LumenViaeWeb.Live.Meditations.List.Row do
  use LumenViaeWeb, :html

  attr :meditation, :map, required: true
  attr :sets, :list, default: []

  def row(assigns) do
    ~H"""
    ...
    """
  end
end
```

---

## Templates and partials

**A LiveView's template goes in a sibling `.html.heex` file**, never in an
inline `render/1`:

```
live/pray/index.ex
live/pray/index.html.heex
```

**Long informational pages split into partials.** Put the sections in
`_partials/` and pull them in with `embed_templates`; each file becomes a
function component named after itself:

```elixir
defmodule LumenViaeWeb.Live.Mysteries.Scripture do
  use LumenViaeWeb, :live_view

  embed_templates "_partials/*"
end
```

```heex
<.joyful />
```

Partials receive everything they need as assigns - they read `@assigns`
passed at the call site, not the LiveView's socket. The mysteries in
Scripture page (`mysteries/_partials/`) uses this pattern.

---

## Where does this go?

**A new query.** A read action on the resource that owns the table, with
its filter as an expression and its sort declared. If it follows another
resource, follow the relationship in the expression. Then a `define` in
`LumenViae.Rosary`'s `resources` block, bang-only for a read.

**A new field.** A migration generated with `mix ash.codegen <name>` after
the attribute is added to the resource, then whatever reads it. Never
`mix ecto.gen.migration` for a Rosary table: the snapshots under
`priv/resource_snapshots/` must keep agreeing with the resources, and
`mix ash_postgres.generate_migrations --check` says whether they do.

**A new rule.** A validation or change on the action it belongs to, in a
module under the resource's directory when it is more than a line. A rule
that only applies to a value being written says so with
`where: [changing(:field)]`, so a row that predates the rule can still
have its other fields edited.

**A new resource.** A file directly under `lib/lumen_viae/rosary/`, mapped
onto its table with `migration_types` for any varchar or int4 column (Ash
would make them text and bigint), its relationships, its identities named
after the unique indexes that exist, a `graphql do type ... end` block
(and a `json_api do type ... end` block if `/api/v2` should reach it;
CategoryCard, served only inside the content document, deliberately has
neither), and
its code interface on the domain. Snapshots, then a migration, with
`mix ash.codegen`.

**A new page.** Pick the `live/` area from the table above, create
`{action}/{action}.ex` and `{action}.html.heex`, add the route inside the
right `live_session`. A page that creates or updates a record builds its
form with `Rosary.form_to_*`. Break out sub-components into their own
directories as it grows; split a long informational page into `_partials/`.

**A new piece of shared UI.** `components/` if more than one area uses it;
next to the page if not.

**Presentation logic.** Next to the LiveView that needs it. If it is a rule
about the domain rather than about the screen, it belongs on a resource
instead.

---

## Design tokens

Defined in `assets/css/app.css` and consumed as Tailwind v4 utilities.
Never hardcode a hex value in a template.

The public site is **Candlelit**: the iOS app's default theme, "a dark
chapel lit by warm gold", drawn the way the app draws it
(`ios/app/DesignSystem/`; the measured write-up of 14 October 2026 is
`app-style.md` in the website-polish run). Every page is night on a
gradient darker at the top and foot, with light ink and gold for every
label, accent and action. Cinzel for every heading, label and button; EB
Garamond for reading, its italic for every quiet line. Lists are ruled
ledgers, not cards; pictures are the app's old-master paintings, on
painted tiles. The app's motifs: lancet arches, the diamond-and-cross
ornament, Roman numerals, colophon quotes.

**Colors** (contrast is against `night` unless the Use column says so)

| Token | Value | Use |
| --- | --- | --- |
| `night` | `#0A0A15` | the page ground (the middle of the page gradient on `<html>`) |
| `night-deep` | `#050509` | the top and foot of the gradient, the header, the footer, a hero band |
| `night-raised` | `#151521` | cards, panels, the prayer page's sheets |
| `night-elevated` | `#1E1E2E` | the chosen segment of a choice or chip |
| `night-border` | `#352E23` | decorative hairlines only: the app's gold at 20% (1.5:1) |
| `night-line` | `#8C753F` | a border that marks a control: chips, fields, outlines; the app's gold at 60% (4.4:1; 4.1:1 on raised) |
| `ink-light` | `#F6F1E4` | primary text (17.5:1) |
| `ink-muted` | `#8B8BA5` | secondary text, italic lines, captions (5.9:1; 5.5:1 on raised, 5.0:1 on elevated) |
| `gilt` / `gilt-light` | `#E3BC5B` / `#F3D89A` | the accent (10.9:1 / 14.2:1): labels and kickers, numerals, the gold button with `night` text, quiet actions, the lit bead, the focus ring; `gilt-light` for section headings and chosen segments |
| `sky` | `#C9B98F` | the app's soft accent: links and a set's kinds (10.1:1) |
| `night-rubric` | `#D07A6E` | the app's rubric text: a prayer's directions and the marks ℣ ℟ ✠ on the Prayer Book's pages, nothing else (6.3:1; 5.8:1 on raised) |
| `marian` | `#2E3D66` | True Devotion's cloth: its cover and the halo behind it, nothing else; never text |
| `cloth-imitation`, `cloth-story`, `cloth-confessions`, `cloth-glories`, `cloth-practice` | `#44301E`, `#5E3140`, `#3D3A24`, `#1F3A5A`, `#5A4A2A` | the Spiritual Reading books' cloths (the app's `bindingColor`), each book's cover and nothing else; never text |
| `vellum` | `#F6F0E2` | the reading page |
| `vellum-ink` / `vellum-muted` | `#2A211C` / `#6A5B4E` | text on vellum (13.9:1 / 5.7:1) |
| `vellum-gold` | `#7A5A1E` | small rubrics on vellum: verse numbers, references, list markers (5.6:1) |
| `vellum-border` | `#E3D7BF` | rules on vellum |

Hairlines and rims are the app's gold at opacity, written as
`rgba(227, 188, 91, a)` in `app.css`: 0.15 between ledger rows, 0.2 to
0.3 on card and tile rims, 0.4 on a section label's rule.

`gilt`, `sky` and the `ink-*` tokens never go on vellum (they fail), and
the `vellum-*` text tokens never go on night.

`navy`, `gold`, `parchment`, `cream`, `brown` and `rubric` are the palette
the whole site had before the redesign. Only the admin console uses them
now; no public template may.

**Where vellum goes.** The Scripture passages on `/mysteries` and the
privacy policy body (`.reading-vellum`), and the prayer page's meditation
when the reader chooses it ("Reading page" in the prayer page's Text sheet). The
meditation is on night by default, as the app's reader is. Everything else
is night.

**Fonts**

| Utility | Family | Use |
| --- | --- | --- |
| `font-display` | Cinzel 400-600 | every heading, title, label and button, as the app's `titleFont`, `headlineFont` and `labelFont`. Headings are written in title case and never uppercased (Cinzel's lowercase is its small capitals); labels and buttons are uppercase and tracked |
| `font-garamond` | EB Garamond 500/600, italic 500 | all body, reading and quotation text; the italic for every quiet line (a subtitle, a fruit, a note) |
| `.kicker` | Cinzel, 12px tracked caps, `gilt` | the label above a heading or group; never below 12px |
| `font-cinzel-decorative` / `font-ovo` / `font-work-sans` | Cinzel Decorative / Ovo / Work Sans | admin surfaces only |

Reading text is at least 17px on a phone; the body is 19px.

The fonts are self-hosted (`priv/static/fonts`, Latin subset woff2) and
declared in the fonts block at the top of `app.css`, each with a fallback
face on Times New Roman sized to match, so the swap does not move the page.
Only Cinzel 400 to 600, EB Garamond 500 and 600 and EB Garamond italic 500
exist: ask for no other weight, and `strong` is 600.

**The mark.** `<.logo />` in `CoreComponents` is a gold lancet arch
holding a four-pointed star whose long lower ray falls toward the
threshold. It is final art in its own gold gradient, served as an `<img>`
from `priv/static/images/logo/`: never redraw or recolour it. Variants:
`:symbol` (the footer), `:compact` (a heavier arch for 32px and below) and
`:lockup` (the symbol beside the LUMEN VIAE wordmark; the header). Size it
by height through `class`. The same mark is `priv/static/favicon.svg`,
`favicon.ico`, `favicon-16/32/48.png`, `apple-touch-icon.png` (180),
`icon-192.png`, `icon-512.png`, `icon-maskable-512.png` (all named by
`site.webmanifest`); change them together. `og-image.png` (1200x630, the
default share image) carries the mark inside the store art's share card,
composed by the iOS repo's `Tools/AppStore/screenshots/compose`. The browser chrome's `theme-color` is the
mark's candlelit `#0A0A15`.

Shared vocabulary, each the public twin of an app component:

- `.btn-gold` / `<.gold_cta>`: the app's `GoldCTAButton`, a pill of gold
  brightening to the right with night Cinzel capitals and a soft gold
  halo. One per screen.
- `.btn-text`: the app's `QuietGoldButton`, bare gilt Cinzel capitals.
  Every other action.
- `.btn-outline-gold`: an outlined capsule, for the few secondary actions
  that need a shape.
- `.section-label` (Cinzel capitals in gilt with a gold rule) and
  `.section-heading` (Cinzel in `gilt-light`, an italic line under it);
  `.rule-label` centres a word between two fading rules.
- `.row-list` / `.row-link` / `.row-title` / `.row-fact`: the ruled
  ledger, rows on the page with gold hairlines between, a rounded picture
  (`.arch-thumb`, `<SetPortrait.set_portrait>`) or an arched icon frame
  (`.glyph-badge`), a Cinzel title, a tracked fact, a quiet chevron.
- `.mystery-ledger`: today's mysteries on the home page, a gilt numeral,
  the name and the fruit in italic.
- `.paint-tile`: the app's mystery card and set tile, the picture
  full-bleed under a dark fall-off, the name in Cinzel on it, a gold rim.
- `.lancet-hero`: the home hero, the app's `ArchHero`: today's painting
  in a pointed arch with two gold rims and a halo, dissolving into the
  page under the words.
- `.painting-frame` (a painting beside a title) and `.mystery-thumb` (the
  small arch beside a mystery in a list).
- `.badge-capsule`: the app's hero badge.
- `<.sacred_divider>`: the app's ornament, rules, diamonds, Latin cross.
- `<.arch_frame>` (lancet-arch frame for a devotional painting),
  `.hairline-card` (a raised card with a gold rim), `.reading-vellum`,
  `.kicker`.

Pictures of the mysteries are the app's paintings
(`LumenViaeWeb.Components.MysteryPainting`), never inverted or recoloured;
an uploaded painting wins. Quotes are set as centered colophons between
dividers, never as filled bordered panels.

The focus ring is `gilt` on night and `vellum-ink` on vellum (the
`--focus-ring` variable in the site shell). Every control is at least 44px
tall and no public text is below 12px.

Long passages are set upright, not italic - italics are for short asides,
citations and captions. Keep body measure around 60-65 characters
(`max-w-[60ch]`).

---

## The admin console

Everything under `/admin` is a **console**, and it deliberately does not look
like the site.

The public pages are night, Cinzel and EB Garamond, with vellum for
some reading. That is right for a page someone prays or reads a paragraph of at
a time. A console is scanned, not read: it wants density, alignment, one type
family with tabular figures, and colour reserved for status so that an amber
cell means something. Every gold rule that only decorates is a rule the eye
has to discount before it can find the number it came for.

So the console keeps navy and gold for its navigation and its accents, and
takes a neutral warm-grey ground, hairline rules and Work Sans for everything
else.

**Its own layout.** `layouts/root_admin.html.heex` carries no site header and
no footer - the way out is in the navigation rail. The `:admin_layout`
pipeline in the router selects it for the `/admin` scope and for the login
page.

**Its own tokens**, in `assets/css/app.css` under `--color-admin-*`. Never
reach for a public-site colour inside the console, or a console colour
outside it.

| Token | Use |
| --- | --- |
| `admin-shell` / `admin-shell-raised` | the navigation rail, and its active row |
| `admin-canvas` | the page ground |
| `admin-surface` / `admin-sunken` | panels and tables; table headers, hover rows, insets |
| `admin-hairline` / `admin-hairline-strong` | 1px rules; input and button borders |
| `admin-ink` / `admin-ink-soft` / `admin-ink-faint` | primary, secondary and label text |
| `font-admin` | Work Sans, the console's only family |

The status families (`positive`, `caution`, `notice`, `danger`) are shared
with the site and keep their meaning here.

**Its own vocabulary**, in `LumenViaeWeb.Components.Admin`, imported globally:

| Component | Use |
| --- | --- |
| `<.admin_page>` | the shell: the rail in its sections (a Menu button below `lg`), sticky page header, canvas |
| `<.panel>` | every card; `flush` for one whose body is a table |
| `<.metric>` | one figure in a metric row, with an optional delta |
| `<.admin_badge>` / `<.category_badge>` | status pills |
| `<.field>` / `<.form_actions>` | one labelled control; the row that closes a form |
| `<.callout>` | a standing note about why a record is not behaving as expected |
| `<.filter_select>` / `<.filter_search>` / `<.filter_summary>` | filter controls and the bar under them |
| `<.segmented>` | a choice among a few, all in view, each a link (a period, a view of a page) |
| `<.day_chart>` / `<.bar_list>` | the two charts, both HTML and CSS - no chart library; a column names its day on hover, a bar is drawn behind its row's name |
| `<.empty_state>` | a list with no rows |

The rail groups its items under headings (`@nav_sections` in
`Components.Admin`, by an item's key). A screen added to `@nav_items` and
named in no section lands under Library, so a new screen needs no second
edit.

A screen leads with the few figures it is opened for and puts the rest a
click away: the Dashboard opens on four, the Analytics screen on three with
one shown in detail at a time, and a table nobody reads daily is folded
under its panel (`<details>`), never dropped.

CSS classes for the pieces that are not components: `.admin-btn` with
`-primary`, `-secondary`, `-ghost`, `-danger`; `.admin-input` and
`.admin-textarea` for forms, `.admin-field` for the shorter filter controls;
`.admin-table`; `.admin-eyebrow` for tracked-caps labels; `.admin-figure`.

**The System screen** (`/admin/system`) is the machinery's dashboard, as
the Dashboard is the library's: the release and the VM, the database's size,
connections, cache hit ratio and largest tables, each queue's jobs by state
(every count a link into Oban Web, filtered), the recent failures with
their last error, the crontab with its next and last runs and a Run now,
the Office cache on every machine with its last warm and an Empty, and the
third-party probes, which fill in after the page is up. See "The Ops
domain".

**History** sits at the foot of the meditation, set, mystery and author
edit pages (`Components.History`, with `Live.Admin.History` holding the
few lines each page shares): every version newest first, the admin who made
it (`belongs_to_actor` on the version resources; blank for an operator's
shell), the fields it changed, as a word diff for long text, and Restore.
Restoring puts back the fields the update action accepts, through that
action, so it is validated like an edit and is itself a version that can be
undone. A record older than its history has an update as its oldest
version, and the panel says what it changed from was never kept rather than
listing every field as changed. The domain's way in is
`Rosary.list_history/2`, `restorable_fields/1` and `restore_version/3`.

**Narration** sits on the meditation edit page above History: each voice,
recorded or not and when, and any recording queued or running, following
the audio jobs live. Record queues a missing voice and Record again is a
confirmed, paid second take, both through `Curation.AudioRegeneration` as
the signed-in admin. A recording reads the saved text.

**The Images screen** (`/admin/images`) is every painting the server
serves on one page (`Rosary.paintings_in_use/1`): each set's, each
author's portrait, each mystery's and each category card, with where it
shows, filtered by kind. Remove takes one down through
`RemovedArtwork`'s `:remove`, which, in one transaction, clears the
record's key and measurements (the fragment's `:remove_artwork`; the
credit stays) and keeps them in `removed_artworks`. Removed, at the foot,
lists those, and Restore writes the key back through `:record_artwork`.
Nothing is deleted from S3, so a removal can always be undone; the
clients fall back as for a record that never had a painting.

Find better marks a painting that stays in use as one to replace
(`ArtworkToReplace`'s `:mark`, one row per record in
`artworks_to_replace`, holding the key of the painting marked). The To
replace filter lists the marked ones (`Rosary.paintings_to_replace/1`), and
so does the MCP's `list_paintings_to_replace`. A mark counts only while
the record still shows that key, so uploading a new painting, or taking
it down, clears it with nothing else to do; Keep it takes it off by hand.

The App paintings tab is the painting library: every painting the apps
show, by the name of the copy they carry (`LumenViae.Rosary.Painting`).
Each has a page of its own (`/admin/images/paintings/:id`) to upload a new
picture, edit its description and credit, choose what it is shown with
(`PaintingAssignment`) and restore an earlier version. The apps read both
from `GET /api/v2/paintings` and keep their own copy of anything not
there. The website's static images are files, not here.

**The Prayer Book screen** (`/admin/prayer-book`) lists the prayers, the
topics, the orders of prayer with the songs to Mary, and the novenas, a tab
each, and opens each on one page (`Live.Admin.PrayerBook.Entry`) whose
fields are a list by kind (`Live.Admin.PrayerBook.Kinds`). Lists kept in
order (a topic's sections, an order's prayers, a novena's chants) are
drafted on the page and saved with the form. Adding a novena, or a day to
one, is done with Claude's tools (docs/MCP.md).

**The Admins screen** (`/admin/admins`) is described under "The Accounts
domain".

**The Completions screen** (`/admin/completions`) is where the dashboard's
completion figures lead: a period, the filters (set, surface, country,
aloud) in the query string, and the breakdowns by day, set, form, place,
surface, language and hour, every bar narrowing the page. It is one read,
`Rosary.completion_report/3` over `Completion`'s `:report` action.

**The Analytics screen** (`/admin/analytics`) is everything that is counted
over one period (`days` in the query string): three headline figures,
Rosaries finished, the apps' other devotions and the website's page views,
each beside the same number of days just before it. A headline is also the
way to its detail (`view`): the days as a chart, the breakdowns as ranked
bars, and the full tables folded under them. It is three admin-only reads,
`Rosary.count_rosaries_by_form!/2`, `Rosary.count_devotions_by_event!/2`
and `Rosary.page_view_report!/2`, each taking a number of days or `nil`, so
anything else built for admins can call the same ones; the page reads twice
the period to have the one before. docs/COMPLETION_ANALYTICS.md says what
each count means.

**Phoenix LiveDashboard** is at `/admin/live`, behind the console's guard
like Oban Web, in every environment: processes, ETS, ports, and the metrics
in `LumenViaeWeb.Telemetry`, Oban's job durations, waits and failures
among them. It can kill a process, so it is an admin's tool. It is mounted
without `env_keys`, because the environment holds every secret the app has.
Its Ecto Stats page (ecto_psql_extras) reads Postgres's own statistics:
index use, bloat, cache hits, locks and long-running queries. See
docs/DEV_TOOLS.md.

### Two rules the console screens follow

**Lists default to what the public is being served.** The meditation sets
list starts on live sets, the meditations list on active meditations. The
curator's normal question is about what is in circulation; the archive is one
select away and is counted in the metric row above the table. Defaults are
left out of the query string, so a URL carries what differs from the default
view rather than the whole form.

**A long page is cut by the address, not by scrolling.** The meditations list
shows fifty rows a page (`?page=`, left out on the first), and Audio Rosary
opens one part of the catalogue at a time (`?section=`, the prayers by
default) under a row of tabs that say how much of each part is recorded.
Filters, the voice and the page all live in the query string, so any view can
be linked to.

**Every number is a link.** A count with no way through to the rows it counts
is trivia. Each metric tile and each dashboard health row lands on the admin
list already filtered to exactly those rows - which means a health check and
a list filter have to be added together, or the link goes nowhere useful.

### Health reports on live content only

The dashboard's checklist counts problems with content the public can reach.
A set hidden because one of its meditations is archived, or because it has
none yet, is **one** problem,
listed once under its own heading - not counted again under "no artwork",
"incomplete" and "no labels". Rows that read zero are dropped entirely, so
"nothing outstanding" means the list is genuinely empty.

Background jobs are the one exception to "content only": a job that was
discarded (it used every attempt and will not run again) is a danger row,
one waiting to retry a caution, each linking to Oban Web filtered to those
jobs, with the queues they are in as the row's names. They are counted by
`LumenViae.Ops.queues/0`, the same figures the System screen shows.

The cross-resource part of that is a read action on `Meditation`
(`:public_missing_audio`, behind `Rosary.public_meditation_ids_missing_audio/0`),
and the set-shaped part is computed in the LiveView from the already-loaded
list, which is presentation filtering in the sense described above.

### Completions are recorded on a press, never on a view

`Rosary.record_completion/3` is called from exactly two places: the
`"complete"` event in `live/pray/index.ex`, fired by the button at the end of
the last mystery, and the iOS app's `POST /api/completions`; GraphQL's
`recordCompletion` and `POST /api/v2/completions` are the same write
through the resource's own action. It
used to fire when the last mystery came into view, which anything crawling
the site got for free - so the analytics counted crawlers as people who had
prayed a Rosary. Do not reattach it to navigation.

### Page views are counted on the server, as totals

`LumenViaeWeb.PageViews` is a plug in the `:browser` pipeline for full page
loads and the public live session's `on_mount` for links inside the site,
which make no request. The hook must count only a socket opened by
navigating (`_live_referer`, with `_mounts` of zero): a full load connects a
socket as well, so counting every connected mount would count each page
twice, and each reconnect again. It hands `Rosary.count_page_view/2` the
route's template, and nothing about the visitor is kept. Do not add a column
that tells one visitor from another: that is the promise the privacy policy
makes.

### What a completion records about where it came from

A completion carries an approximate place, the surface it was prayed on,
whether the spoken Rosary was on, and, from a client that sends them, a
timezone and a locale. None of it requires asking anyone for anything: the
place is derived from the address the request arrives on, and the rest is
reported.

The surface is `"web"`, `"ios"` or `"android"`. The website and v1's
REST controller say which they are (`"web"`, and `"ios"`, since only the
iOS app calls v1). `:record_from_app`, behind GraphQL and `/api/v2`,
reads it from the user agent the server put in the action context, in
`Completion.AppSource`: `"android"` when the agent contains `Android`, in
any case, and `"ios"` otherwise, a missing agent included, since every app
build before the Android one is an iOS build. The Android app sends
`LumenViae-Android/<versionName> (Android <release>; <model>)`; no
attribute on the write names a platform.

No build of the iOS app sends `time_zone` or `locale` (see
docs/IOS_API_CONTRACT.md, section 6); the server accepts both from any
client that does, and on iOS they would be readable from `TimeZone.current`
and `Locale.current` without a prompt. Core Location is deliberately not
used.

Four rules hold this together, and breaking any of them changes what the
published privacy policy promises:

1. **The address is truncated before it is stored.**
   `Geolocation.anonymize/1` keeps the IPv4 `/24` or the IPv6 `/48` and
   `ip_prefix` holds only that. The full address exists in memory long
   enough to key the rate limit and decide whether a lookup is worth
   scheduling, and is never written down - not on the row, and not in a
   job's arguments. The lookup itself is keyed by the stored prefix, and
   the prefix is all the provider is sent.
2. **Nothing links two completions.** No account, device or install
   identifier, however rotated. Two Rosaries from the same phone are
   indistinguishable from two prayed by strangers.
3. **The lookup never runs on the request path.**
   The completion's create actions write the row, and
   `LumenViae.Rosary.Completion.Stamp` enqueues the `:locate` job once the
   write has committed; the job fills the place in (see "Background
   jobs"). It survives a restart and is retried if it fails. A third
   party being slow must not be felt as a slow Rosary, and a third party
   being down must not fail a completion. The cost is that a row is
   briefly placeless, and stays so for good if every attempt fails - which is
   why the dashboard shows how many rows in the period actually have a
   place. The address reaches the action as its context, never as an
   input, so no client can name one.
4. **The privacy policy is part of the feature.**
   `live/privacy_policy/index.ex` describes all of the above, names the
   geolocation provider, and is edited in the same change as the code. It is
   also the App Store listing's policy, so it cannot be allowed to drift.

Client-supplied strings (`time_zone`, `locale`) come from a request body and
are length-bounded on the resource. Anything that is not a string is
dropped by the controller rather than allowed to fail the completion.

### Crawlers are kept out of the figures

Two layers, guarding different things, and only the second is load-bearing.

`LumenViae.BotDetection` matches user agents (`LumenViaeWeb.BotDetection`
delegates to it and reads the agent off a request). REST and GraphQL ask it
in front of the write; `Completion.:record_from_app` also asks it itself,
on the agent the server put in the action context, which is the only check
`/api/v2` has. It is hygiene, not
security - an agent string is whatever the caller says it is - and it
catches the crawlers that announce themselves honestly. Its generic match is
bounded on the left so `Cubot` and its relatives are not read as bots; a new
crawler that runs a word into `bot` has to be named in `@named_agents`. A
*missing* agent is treated as unknown rather than as a bot, because the
apps' agents are set outside this repo and refusing a blank one would take
an app's analytics silently to zero. The apps must not send an HTTP
library's default agent: OkHttp's `okhttp/4.12.0` is on the list, so the
Android app sends its own (see "What a completion records about where it
came from"), and the tests pin that it passes.

A request can also say that it is a test (`LumenViaeWeb.TestTraffic`: the
header `x-lumenviae-test: 1` or the cookie `lv_test=1`). It is answered as a
visitor's is and counted nowhere. The `:browser` pipeline puts the answer in
the session for the LiveViews, and `Graphql.PutRequestContext` puts it in the
action context for GraphQL and `/api/v2`. See "Our own tests" in
[COMPLETION_ANALYTICS.md](COMPLETION_ANALYTICS.md).

The rate limit on the completion actions caps completions per address per
hour, and is the part that still holds when the agent string is a lie. It
is keyed on the caller's address, not the stored prefix, because telling
neighbours apart is the whole job; for IPv6 that address is the /64 (see
"Rate limits"). It is per-machine ETS. Production runs one machine, so
the ceiling is the configured number, but the counters reset on every
deploy, and with more machines the real ceiling would be that many times
the number. That is fine for what the limit is for - stopping a script, not
metering - but it is not a precise quota. Making it exact needs a shared store, not a smaller
number. See "Rate limits" under the domain.

`LumenViaeWeb.ClientIP` finds the address, and reads only the header the
proxy in front writes (`X-Real-IP` from Caddy on the Droplet, set by
`CLIENT_IP_HEADER`) and the socket peer. `X-Forwarded-For` is deliberately not read from either
end.

That is the correction to a bug worth keeping in mind. The header was read
rightmost-first, on the reasoning that the hosting proxy of the time
appended the client's address so the left of it - which is caller-supplied
and spoofable - could be ignored. It appended *its own* address. The first
Rosary recorded in production came from that proxy's anycast range, and was
duly reported as prayed in Chicago. Every completion would have agreed with every other, and
the figures would have looked entirely plausible.

The general lesson is that which entry in `X-Forwarded-For` is the client
depends on the proxy layout, which this module cannot know. So it reads the
two unambiguous things instead. **Changing the proxy in front, or putting a
CDN in front of it, means revisiting this setting** - the header would stop
arriving and every request would be attributed to the peer, which behind a
proxy is the proxy (`CLIENT_IP_CLOUDFLARE` covers Cloudflare's).

A LiveView does not read that header from the socket: `connect_info`'s
`:x_headers` collects only headers beginning with `x-`, which leaves out
`CF-Connecting-IP`, and one route for every header is simpler. So
`LumenViaeWeb.Plugs.PutClientIP` reads it during the ordinary HTTP request
and puts it in the session, which is signed and therefore not editable by
the caller, and the prayer LiveView reads it from there.

`priv/static/robots.txt` asks well-behaved crawlers away from the prayer
flow, the console and the API, and asks the AI-training and SEO crawlers
away entirely. It is a request, not a fence, which is why the two layers
above exist.

### Analytics are reported in Central time

Days on the dashboard start and end in `America/Chicago`, not in UTC - a
Rosary prayed at nine in the evening in Texas belongs to that evening.
`LumenViae.CentralTime` computes the two US daylight-saving rules rather than
taking on a timezone database, and Postgres groups by local day using the
zone name from the same module, so the two halves cannot disagree.

`completed_at` is `timestamp without time zone`, which makes the Postgres
side easy to get backwards: for a naive timestamp, `AT TIME ZONE zone` means
"this value is already in `zone`" and converts *out* of it. A single
conversion therefore shifted every row the wrong way by the offset and filed
each Rosary prayed between seven in the evening and midnight Central under
the following day. `Completion`'s `local_day` calculation stamps the value
as UTC first and only then converts - `(? AT TIME ZONE 'UTC') AT TIME ZONE ?`
- and the doubled clause is load-bearing.

### Signing in

`/admin/login` is the console's own LiveView, in the console's design. It
posts a plain form to AshAuthentication's password route
(`/admin/auth/admin/password/sign_in`), and `LumenViaeWeb.AuthController`
puts the admin in the session or sends the form back with a flash. Signing
out is `DELETE /admin/session`, which revokes the token. Attempts are
throttled per address (an IPv6 caller by its /64) and per email in front of
the route, by
`Plugs.ThrottleSignIn`; see "Rate limits" for why that is a plug.

In production the session cookie is `secure`, and the endpoint forces
HTTPS with HSTS (`force_ssl` in config/prod.exs): a one-year max-age
since 23 Nov 2026 (it began at one day, since HSTS sticks in browsers),
without includeSubDomains; the proxy's `X-Forwarded-Proto` trusted, since
the proxy (Caddy on the Droplet) ends TLS; and `/healthz` excluded, so a check
over the private network gets its answer rather than a redirect.

`:load_from_session` in the browser pipeline puts the signed-in admin in
`current_admin`, having checked the token is genuine, unexpired and not
revoked. `Plugs.RequireAdmin` refuses an `/admin` request without one, and
the `{LumenViaeWeb.UserAuth, :require_admin}` hook refuses an admin socket
without one, so live navigation into the console is checked too. The site,
the login and the console are three live sessions for that reason.

### Signing in locally

`config/dev.exs` sets `:skip_admin_auth`, and `Plugs.RequireAdmin` signs in
the dev admin (`dev-admin@lumenviae.local`, which `priv/repo/seeds.exs`
creates in development only, with a random password) instead of turning
the check off. So the console runs its policies with a real actor, and the
LiveView hook, the sign-out form and `@is_admin` all behave exactly as in
production. The branch is compiled only in dev and test, so it does not
exist in a release, and no other config file sets the flag. If `/admin`
sends you to the login page locally, run `mix run priv/repo/seeds.exs`.
Because the skip signs in again whenever there is no session, signing out
locally lasts only until the next page, and each sign-in adds a row to
`admin_tokens`; set the flag to false in `config/dev.exs` to try the real
login.
