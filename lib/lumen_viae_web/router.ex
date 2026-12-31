defmodule LumenViaeWeb.Router do
  use LumenViaeWeb, :router

  use AshAuthentication.Phoenix.Router
  use AshAuthentication.Phoenix.Oauth2Server.Router

  import AshAdmin.Router
  import Oban.Web.Router
  import Phoenix.LiveDashboard.Router

  # A fuller Content Security Policy, sent as Report-Only first (security
  # pass NIT 2): browsers only warn in the console, so nothing visible can
  # break while it is checked against every page. Phoenix's enforced
  # default (`base-uri 'self'; frame-ancestors 'self'`) still applies. Media
  # and images come from the assets bucket and, for Spiritual Reading, the
  # Internet Archive and LibriVox, so they allow any https host for now.
  # The analytics tags (Components.SiteTags) need the script hosts below;
  # what they send goes to cloudflareinsights.com, the google-analytics.com
  # and clarity.ms hosts and c.bing.com, which `https:` already allows.
  @csp_report_only Enum.join(
                     [
                       "default-src 'self'",
                       "script-src 'self' 'unsafe-inline' https://static.cloudflareinsights.com " <>
                         "https://www.googletagmanager.com https://*.clarity.ms",
                       "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com",
                       "font-src 'self' https://fonts.gstatic.com",
                       "img-src 'self' data: blob: https:",
                       "media-src 'self' blob: https:",
                       "connect-src 'self' wss: https:",
                       "object-src 'none'",
                       "form-action 'self'",
                       "base-uri 'self'",
                       "frame-ancestors 'self'"
                     ],
                     "; "
                   )

  pipeline :browser do
    plug :accepts, ["html"]
    plug LumenViaeWeb.Plugs.CanonicalHost
    plug :fetch_session
    # Puts the signed-in admin, if any, in `current_admin`: the session's
    # token is verified and must still be stored and unrevoked.
    plug :load_from_session
    # Must follow :fetch_session, and must come before any LiveView that
    # reads the address out of the session. See Plugs.PutClientIP.
    plug LumenViaeWeb.Plugs.PutClientIP
    # The same for a visit that says it is a test, which nothing counts.
    plug LumenViaeWeb.TestTraffic
    plug :fetch_live_flash
    plug :put_root_layout, html: {LumenViaeWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers, %{"content-security-policy-report-only" => @csp_report_only}
    # Counts the page once it has been answered. The console is left out by
    # the plug itself.
    plug LumenViaeWeb.PageViews
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  # The GraphQL API. Off the browser pipeline like the rest of /api: no
  # session, no CSRF token, and no canonical-host redirect, which would turn
  # a client's POST into a GET. Every response is private and uncacheable,
  # because a query may select presigned audio URLs. See docs/GRAPHQL.md.
  pipeline :graphql do
    plug :accepts, ["json"]
    plug :put_private_cache_control
    plug LumenViaeWeb.Graphql.PutRequestContext
    plug AshGraphql.Plug
  end

  # The versioned JSON:API at /api/v2. Sessionless like the rest of /api,
  # and private and uncacheable like GraphQL, because a request may select
  # presigned audio URLs. PutRequestContext hands the actions the caller's
  # address from the connection, which the completion write stamps. No
  # guard plug: the completion's checks belong on its action, where they
  # cover every API at once. See docs/JSON_API.md.
  pipeline :json_api do
    plug :put_private_cache_control
    plug LumenViaeWeb.Plugs.LibraryCache
    plug LumenViaeWeb.JsonApi.QueryParams
    plug LumenViaeWeb.Graphql.PutRequestContext
  end

  # Only the completion write goes through this. The other API routes serve
  # content that is public on the site anyway, so turning a crawler away
  # from them protects nothing and mostly risks turning away a reader.
  pipeline :api_completions do
    plug LumenViaeWeb.Plugs.RetryAfter, window: :completion
    plug LumenViaeWeb.Plugs.GuardCompletions
  end

  # The console is a tool, not a page of the site: it gets a bare layout with
  # no public header and no footer, so the full height belongs to the work.
  pipeline :admin_layout do
    plug :put_root_layout, html: {LumenViaeWeb.Layouts, :root_admin}
  end

  pipeline :admin do
    plug LumenViaeWeb.Plugs.RequireAdmin
  end

  # In front of the password strategy, so a throttled attempt never reaches
  # bcrypt. See Plugs.ThrottleSignIn.
  pipeline :sign_in do
    plug LumenViaeWeb.Plugs.ThrottleSignIn
  end

  # The MCP server: everything the console does, for an admin's own Claude.
  # No request passes without an access token an admin approved, and one
  # that does runs as that admin, so the policies and the version history
  # see a person. Sessionless: the console's cookie opens nothing here. See
  # docs/MCP.md.
  pipeline :mcp do
    plug :put_private_cache_control

    plug AshAuthentication.Phoenix.Oauth2Server.BearerPlug,
      oauth2_server: LumenViae.Accounts.OauthServer,
      scope: "mcp"

    plug LumenViaeWeb.Plugs.RequireLiveConnection
  end

  # Where Claude registers itself and trades an approval for tokens. Open
  # to anyone by the protocol's design, so capped per address.
  pipeline :oauth do
    plug LumenViaeWeb.Plugs.ThrottleOauth
  end

  # The site, the console's login and the console are three live sessions.
  # LiveView only navigates in place between routes of the same session, so
  # crossing from the site into the console always takes a full HTTP
  # request through RequireAdmin, and the console's own on_mount hook
  # refuses any socket that reaches it without a signed-in admin. Without
  # the split, live navigation from a public page mounted the console over
  # the open socket and no plug ran at all. See LumenViaeWeb.UserAuth.
  # The sign-in form posts to the password strategy's route under here,
  # /admin/auth/admin/password/sign_in; AshAuthentication checks it and
  # hands the outcome to AuthController. CSRF-checked like any form, and
  # throttled before the password is checked.
  scope "/", LumenViaeWeb do
    pipe_through [:browser, :sign_in]

    auth_routes(AuthController, LumenViae.Accounts.Admin, path: "/admin/auth")
  end

  scope "/", LumenViaeWeb do
    pipe_through :browser

    delete "/admin/session", AuthController, :sign_out

    # Pages retired to archive/ (see archive/README.md). Their addresses
    # are linked from outside the site, so each answers with a permanent
    # redirect home rather than a 404. /true-devotion left the list when
    # the book itself came to the site.
    for path <- ~w(/dashboard /rosary-methods /saint-carlo /feedback) do
      get path, RedirectController, :home
    end

    # A private Advent devotion behind a soft password. Its own whole page:
    # no header, no footer, not in the menu or sitemap.xml. See AdventHTML.
    get "/advent", AdventController, :show

    # A Rosary somebody was asked to pray, for a reader without the iPhone
    # app. A plain page with no site script: the link's fragment holds the
    # sender's intention, which must not reach the server. The shorter
    # paths are links cut short. See InvitationController.
    get "/pray-together", InvitationController, :show
    get "/pray-together/:category", InvitationController, :show
    get "/pray-together/:category/:form", InvitationController, :show

    # The hook counts a page reached by a link inside the site, which never
    # goes through the pipeline above.
    live_session :public, on_mount: LumenViaeWeb.PageViews do
      # Home page - today's mysteries and every category
      live "/", Live.Home.Index

      # All 20 mysteries of the Rosary
      live "/mysteries", Live.Mysteries.Scripture

      # The 33-day Consecration, as the app's Consecration tab: the
      # introduction, the feast chooser and the waiting page (the plan is
      # the browser's), a day and its prayers and readings stepped through,
      # and the Act made
      live "/consecration", Live.Consecration.Index
      live "/consecration/act", Live.Consecration.Act
      live "/consecration/days/:n", Live.Consecration.Day

      # The Prayer Book, as the app's Prayers tab: the shelves and the
      # search, a chapter, an order of prayer and praying it, and a prayer
      live "/prayers", Live.Prayers.Index
      live "/prayers/topics/:chapter_id", Live.Prayers.Chapter
      live "/prayers/orders/:order_id", Live.Prayers.Order
      live "/prayers/orders/:order_id/pray", Live.Prayers.Order.Pray
      live "/prayers/:prayer_id", Live.Prayers.Prayer

      # The Chant Library, as the app's Chant tab: the sections, songs to
      # Mary and sung sets with the search, a section's shelf (or the Mass
      # of the Angels'), Sets of Chants and a sung set's page, and a chant
      # with its recording and words
      live "/chant", Live.Chants.Index
      live "/chant/sections/:section_id", Live.Chants.Section
      live "/chant/sets", Live.Chants.Sets
      live "/chant/sets/:occasion_id", Live.Chants.Set
      live "/chant/:chant_id", Live.Chants.Chant

      # Hours of Prayer, the Divine Office as the app's: today's hours, a
      # month's calendar, another day's hours, and one hour read
      live "/hours", Live.Hours.Index, :today
      live "/hours/calendar/:year/:month", Live.Hours.Calendar
      live "/hours/:date", Live.Hours.Index, :day
      live "/hours/:date/:hour", Live.Hours.Hour

      # The Daily Missal, the 1962 Mass as the app's: today's Mass, the
      # Order of Mass, a month's calendar, and another day's Mass
      live "/missal", Live.Missal.Index, :today
      live "/missal/order-of-mass", Live.Missal.Ordo
      live "/missal/calendar/:year/:month", Live.Missal.Calendar
      live "/missal/:date", Live.Missal.Index, :day

      # True Devotion, St. Louis de Montfort's book, as the app's reader:
      # its title page and a chapter read in place
      live "/true-devotion", Live.TrueDevotion.Index
      live "/true-devotion/:chapter_id", Live.TrueDevotion.Chapter

      # Explore, as the app's: the site's directory, and one search over
      # the mysteries, the Prayer Book, the chants and the meditation sets
      live "/explore", Live.Explore.Index

      # Spiritual Reading, the app's shelf of public-domain books: the
      # shelf, a book's page and a chapter read in place (from 1), the text
      # fetched from Project Gutenberg by the server
      live "/spiritual-reading", Live.SpiritualReading.Index
      live "/spiritual-reading/:book_id", Live.SpiritualReading.Book
      live "/spiritual-reading/:book_id/:chapter", Live.SpiritualReading.Chapter

      # The iPhone app's landing page
      live "/app", Live.Home.App.Index

      # Privacy policy (for iOS App Store listing)
      live "/privacy-policy", Live.PrivacyPolicy.Index

      # Sources & Credits: where every prayer, painting, chant and book comes from
      live "/credits", Live.Credits.Index

      # Browse meditation sets by mystery category (public)
      live "/mysteries/:category", Live.Mysteries.CategoryList

      # Prayer experience for a specific meditation set
      live "/meditation-sets/:set_id/pray", Live.Pray.Index

      # The Scriptural Rosary, or no meditation, without choosing a set
      live "/mysteries/:category/pray", Live.Pray.Index
    end
  end

  # Admin login: the console's layout, but no admin session required yet.
  scope "/", LumenViaeWeb do
    pipe_through [:browser, :admin_layout]

    live_session :admin_login do
      live "/admin/login", Live.Admin.Login
    end
  end

  # Admin routes - a signed-in admin only
  scope "/admin", LumenViaeWeb do
    pipe_through [:browser, :admin_layout, :admin]

    live_session :admin, on_mount: [{LumenViaeWeb.UserAuth, :require_admin}] do
      # Admin dashboard - landing page with navigation
      live "/", Live.Admin.Dashboard

      # Meditations management
      live "/meditations", Live.Meditations.List
      live "/meditations/new", Live.Meditations.New
      live "/meditations/:id/edit", Live.Meditations.Edit
      live "/meditations/import", Live.Admin.MeditationsImport.Import

      # The spoken Rosary's recordings: coverage and a player for each clip
      live "/rosary-audio", Live.Admin.RosaryAudio

      # The running app: release, database, queues, schedule, third parties
      live "/system", Live.Admin.System

      # Who may sign in, and their passwords
      live "/admins", Live.Admin.Admins

      # Completions broken down by day, set, surface, place and hour
      live "/completions", Live.Admin.Completions
      live "/analytics", Live.Admin.Analytics

      # Meditation Sets management
      live "/meditation-sets", Live.Meditations.Sets.List
      live "/meditation-sets/new", Live.Meditations.Sets.New
      live "/meditation-sets/:id/edit", Live.Meditations.Sets.Edit

      live "/authors", Live.Meditations.Authors.List
      live "/authors/new", Live.Meditations.Authors.New
      live "/authors/:id/edit", Live.Meditations.Authors.Edit

      # Mysteries management
      live "/mysteries", Live.Mysteries.List
      live "/mysteries/new", Live.Mysteries.New
      live "/mysteries/:id/edit", Live.Mysteries.Edit
      live "/mysteries/cards/:slug", Live.Mysteries.Card

      # Every painting served, to look through and take down
      live "/images", Live.Admin.Images
      live "/images/paintings/new", Live.Admin.Images.New
      live "/images/paintings/:id", Live.Admin.Images.Painting

      # The Prayer Book: prayers, topics, orders, songs to Mary, novenas
      live "/prayer-book", Live.Admin.PrayerBook
      live "/prayer-book/:kind/new", Live.Admin.PrayerBook.Entry
      live "/prayer-book/:kind/:id", Live.Admin.PrayerBook.Entry
    end
  end

  # Event registration (lib/signup_web): its own pages, layout and look,
  # mounted here through its router seam. Public: /e/:slug, /t/:token and
  # /retreat. Organizers, signed in with the console's login: /organize.
  require SignupWeb.Router
  SignupWeb.Router.public_routes(pipe_through: [:browser])
  SignupWeb.Router.organizer_routes(pipe_through: [:browser, :admin])

  # AshAdmin: a generic browser over every Ash resource, for the cases the
  # console has no screen for, and Oban Web, the background jobs. Each
  # brings its own look and its own live_session, so each gets the
  # console's guard twice over: RequireAdmin on the HTTP request, and the
  # :require_admin hook on every socket mount. Unaliased scope, because the
  # macros name the libraries' own LiveViews.
  scope "/admin" do
    pipe_through [:browser, :admin]

    ash_admin("/data",
      live_session_name: :ash_admin,
      on_mount: [
        {LumenViaeWeb.UserAuth, :require_admin},
        {LumenViaeWeb.AshAdminActor, :lock_authorization}
      ]
    )

    oban_dashboard "/jobs",
      as: :oban_jobs,
      on_mount: [{LumenViaeWeb.UserAuth, :require_admin}],
      resolver: LumenViaeWeb.ObanResolver

    # Phoenix LiveDashboard: the VM's processes, ETS tables, ports and the
    # metrics in LumenViaeWeb.Telemetry, behind the console's guard like
    # Oban Web. It can kill a process, so it is an admin's tool only. No
    # env_keys: the environment holds every secret the app has. ecto_repos
    # adds the Ecto Stats page (ecto_psql_extras): bloat, index use, locks,
    # long-running queries.
    live_dashboard "/live",
      live_session_name: :live_dashboard,
      on_mount: [{LumenViaeWeb.UserAuth, :require_admin}],
      metrics: LumenViaeWeb.Telemetry,
      ecto_repos: [LumenViae.Repo]
  end

  # RFC 9116's security.txt: a 404 until SECURITY_CONTACT is set. Plain
  # text, no pipeline: no session and no Accept check. See
  # SecurityTxtController.
  scope "/", LumenViaeWeb do
    get "/.well-known/security.txt", SecurityTxtController, :show

    # The links that open the iPhone app. Apple takes no redirect and wants
    # JSON, so no pipeline here either.
    get "/.well-known/apple-app-site-association", AppSiteAssociationController, :show
  end

  # Connecting Claude to the MCP server (docs/MCP.md): the page an admin
  # approves it on, behind the session, then the endpoints Claude itself
  # calls. The second takes all of /.well-known, so the two above stay there.
  scope "/" do
    pipe_through [:browser, LumenViaeWeb.Plugs.KnownRedirect, LumenViaeWeb.Plugs.ActAsAdmin]

    oauth2_server_consent_routes(
      oauth2_server: LumenViae.Accounts.OauthServer,
      consent_view: LumenViaeWeb.OauthConsentHTML
    )
  end

  scope "/" do
    pipe_through :oauth

    oauth2_server_protocol_routes(oauth2_server: LumenViae.Accounts.OauthServer)
  end

  scope "/mcp" do
    pipe_through :mcp

    forward "/", AshAi.Mcp.Router,
      otp_app: :lumen_viae,
      tools: true,
      mcp_name: "Lumen Viae",
      instructions: &LumenViaeWeb.Mcp.instructions/1
  end

  # A page of a chant's sheet music for the full score on a chant's page:
  # the bucket's file, fetched by the server because the bucket sends no
  # CORS headers. Bytes, not a page: no pipeline, no session. See
  # ChantScoreController.
  scope "/", LumenViaeWeb do
    get "/chant/scores/:file", ChantScoreController, :show
  end

  # Liveness and the database, for whatever watches the app. Off the
  # browser pipeline (no session, no canonical-host redirect, which a check
  # against a machine's own address would trip) and out of the request log,
  # which a check every few seconds would fill. See HealthController.
  scope "/", LumenViaeWeb do
    pipe_through :api

    get "/healthz", HealthController, :show, log: false

    # Deeper than /healthz, behind a token: 404 without one. See
    # OpsStatusController and docs/DEPLOY_WATCH.md.
    get "/ops/status", OpsStatusController, :show
  end

  # JSON API for iOS app
  scope "/api", LumenViaeWeb.API do
    pipe_through :api

    # Meditation Sets
    get "/meditation-sets", MeditationSetController, :index
    get "/meditation-sets/:id", MeditationSetController, :show

    # Meditations - a fresh narration URL for one meditation (in one voice,
    # ?voice=slug), so a client holding an expired one does not have to
    # refetch its whole set
    get "/meditations/:id/audio", MeditationController, :audio

    # The narration voices a meditation can be heard in
    get "/voices", VoiceController, :index

    # Mysteries
    get "/mysteries", MysteryController, :index

    # Prayers - the consecration chants, withdrawn for want of a licence.
    # Kept only so installed builds get a 410 rather than a bare 404; it
    # signs nothing (see PrayerController)
    get "/prayers/:id/audio", PrayerController, :audio

    # The spoken Rosary: every prayer, announcement and scripture verse
    # recorded in one voice (?voice=slug), as one manifest of signed URLs
    get "/rosary/audio", RosaryAudioController, :show

    # The Divine Office (pre-Vatican II breviary), assembled by a Divinum
    # Officium instance and served as data. The two fixed segments must
    # stay above "/office/:date", which would otherwise swallow them.
    get "/office/versions", OfficeController, :versions
    get "/office/calendar/:year/:month", OfficeController, :calendar
    get "/office/:date", OfficeController, :day
    get "/office/:date/:hour", OfficeController, :hour
  end

  scope "/api" do
    pipe_through :graphql

    # Module.concat keeps the router from depending on the schema at
    # compile time, so changing a resource does not recompile the router.
    # See the "Compile Times" guide in the AshGraphql docs.
    forward "/graphql", Absinthe.Plug,
      schema: Module.concat(["LumenViaeWeb.GraphqlSchema"]),
      pipeline: {LumenViaeWeb.Graphql.Pipeline, :pipeline},
      analyze_complexity: true,
      max_complexity: 500
  end

  # The OpenAPI document: the committed file, served as it is. See
  # LumenViaeWeb.JsonApi.Document.
  scope "/api/v2" do
    get "/open_api", LumenViaeWeb.JsonApi.Document, []
  end

  # Last of the /api/v2 routes: the forward takes everything under it.
  # Module.concat for the reason given at /api/graphql above.
  scope "/api/v2" do
    pipe_through :json_api

    forward "/", Module.concat(["LumenViaeWeb.JsonApiRouter"])
  end

  # The one write the public API exposes, and so the one route that gets a
  # crawler check and a rate limit in front of it.
  scope "/api", LumenViaeWeb.API do
    pipe_through [:api, :api_completions]

    post "/completions", CompletionController, :create
  end

  # The Swoosh mailbox preview in development. LiveDashboard, which used to
  # live here too, is at /admin/live in every environment.
  if Application.compile_env(:lumen_viae, :dev_routes) do
    scope "/dev" do
      pipe_through :browser

      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end

    # An in-browser GraphQL explorer against /api/graphql, development only
    scope "/dev" do
      pipe_through :graphql

      forward "/graphiql", Absinthe.Plug.GraphiQL,
        schema: Module.concat(["LumenViaeWeb.GraphqlSchema"]),
        interface: :simple
    end

    # Swagger UI over /api/v2's OpenAPI document, development only: it loads
    # its script from a CDN, which has no business running on the console's
    # origin in production. The document itself is /api/v2/open_api.
    scope "/dev" do
      get "/api-docs", OpenApiSpex.Plug.SwaggerUI, path: "/api/v2/open_api"
    end
  end

  defp put_private_cache_control(conn, _opts) do
    put_resp_header(conn, "cache-control", "private, no-store")
  end
end
