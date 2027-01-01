defmodule LumenViae.Rosary.Completion do
  @moduledoc """
  A record that someone finished praying a Rosary, in any of its forms
  (`LumenViae.Rosary.CompletionForms`), with the approximate place and the
  surface it was prayed from. Analytics only. Only a Rosary prayed with one
  of this server's meditation sets has a set; one built into an app is
  recorded without, by its category, and the other forms may have none.

  ## What is deliberately not here

  No account, device or install identifier, and nothing that survives from
  one completion to the next. Two Rosaries prayed from the same phone are
  indistinguishable from two prayed by strangers, which is the point: the
  table answers "how many, from where, on what" and cannot be made to
  answer "who".

  `ip_prefix` is a truncated network prefix, never a full address - see
  `LumenViae.Services.Geolocation.anonymize/1`. It is coarse enough that it cannot
  single out a household and specific enough to tell two cities apart.

  `app_version` is the app's release number, the same for everybody on that
  release.

  `prayed_aloud` says whether the spoken Rosary was on. It is `nil` when
  the client did not say, which is every row from before it existed.

  `time_zone` and `locale` are reported by the client. On iOS both are
  readable without any permission prompt, so nothing here is gated behind a
  dialog the reader has to be talked through.

  ## Almost nothing here is public

  A completion can be read back as its id, its set and the moment it was
  recorded, which is the whole of what the REST API answers a write with.
  Every other attribute is private, so no API built on the resource can
  read where a completion came from: the rows are written by the public and
  read only by the admin analytics.

  ## Two ways in

  `:record` is the server-side write, used by the website and the REST
  controller, which say what surface they are. `:record_from_app` is the
  public write: the client says how it was prayed, and nothing else. Which app it is, iOS or Android, is read from the request's
  user agent; see `LumenViae.Rosary.Completion.AppSource`. Neither takes the address or the moment as an input; see
  `LumenViae.Rosary.Completion.Stamp`.

  Mapped onto the existing `rosary_completions` table exactly as the Ecto
  migrations left it, which is why there is no `updated_at`.

  Reach completions through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshGraphql.Resource, AshRateLimiter, AshOban, AshJsonApi.Resource]

  alias LumenViae.Rosary.Categories
  alias LumenViae.Rosary.Completion.AppSource
  alias LumenViae.Rosary.Completion.DiscardTest
  alias LumenViae.Rosary.Completion.HowPrayed
  alias LumenViae.Rosary.Completion.LookUpPlace
  alias LumenViae.Rosary.Completion.NotAutomated
  alias LumenViae.Rosary.Completion.RateLimit
  alias LumenViae.Rosary.Completion.SetIsVisible
  alias LumenViae.Rosary.Completion.Stamp
  alias LumenViae.Rosary.CompletionForms

  @sources ~w(web ios android other)

  @doc """
  The surfaces a completion can be reported from.
  """
  def sources, do: @sources

  # GraphQL's recordCompletion answers with id, meditationSetId and
  # completedAt, exactly the REST response; nothing else is public. The
  # set's id is a GraphQL ID, as it is on the set itself.
  graphql do
    type :completion
    relationships []
    attribute_types meditation_set_id: :id
    argument_input_types record_from_app: [meditation_set_id: :id]
    derive_filter? false
    derive_sort? false
  end

  # The JSON:API answers a recorded completion with the same three fields.
  json_api do
    type "completion"
    show_fields [:completed_at, :meditation_set_id]
    derive_filter? false
    derive_sort? false
  end

  postgres do
    table "rosary_completions"
    repo LumenViae.Repo

    migration_types ip_prefix: :string,
                    city: :string,
                    region: :string,
                    country: :string,
                    country_code: :string,
                    source: :string,
                    time_zone: :string,
                    locale: :string,
                    form: :string,
                    category: :string,
                    app_version: :string

    migration_defaults inserted_at: "nil"

    references do
      reference :meditation_set, on_delete: :delete, index?: true
    end

    custom_indexes do
      index [:completed_at]
      # A set's completions in a range: the dashboard's most-prayed ranking
      # counts them per set (MeditationSet's completion_count).
      index [:meditation_set_id, :completed_at]
      index [:country_code]
      index [:source]
    end
  end

  # Where the counters live. The limit itself is `RateLimit`, on both
  # actions that record a completion, rather than a `rate_limit` entry here:
  # see its moduledoc.
  rate_limit do
    backend LumenViae.Limits.Backend
  end

  # The place lookup, as a background job. `Stamp` enqueues one for each
  # completion that can be placed, once the row has committed; nothing
  # polls for unplaced rows, so there is no scheduler. The job's arguments
  # are the completion's id and nothing else: the lookup reads the stored
  # prefix, so the full address is never written into a job. A completion
  # that already has a place no longer matches `where`, and its job is
  # cancelled rather than run twice. See docs/ARCHITECTURE.md, "Background
  # jobs".
  oban do
    triggers do
      trigger :locate do
        action :add_place
        queue :geolocation
        # Recent rows only. A completion the provider could not place keeps
        # a nil country for good, so without a limit every sweep would ask
        # about every one of them again, forever. Two days is long enough
        # to outlast an outage of the provider and short enough that the
        # sweep stays a handful of rows.
        where expr(
                not is_nil(ip_prefix) and is_nil(country_code) and
                  completed_at > ago(2, :day)
              )

        # Each completion is enqueued once it commits (Completion.Stamp).
        # This hourly sweep picks up the ones whose lookup ran out of
        # attempts during an outage, or was never enqueued because the
        # insert failed. Unique by record while a job waits, so a lookup
        # already queued is not queued twice.
        #
        # At most 25 a run, newest first, so the
        # sweep can never ask the provider more than 600 times a day
        # however many rows are placeless: ipapi.co's free tier allows
        # 1,000, and the completions themselves need the rest.
        scheduler_cron "23 * * * *"
        scheduler_module_name LumenViae.Rosary.Completion.LocateScheduler
        record_limit 25
        sort completed_at: :desc, id: :desc
        # The where clause depends on the time, so a keyset stream could
        # skip a row between batches.
        stream_with :full_read
        read_action :awaiting_place
        worker_read_action :read
        max_attempts 3
        # The lookup is an HTTP call, made before the update's own
        # transaction opens; locking the row first would hold a connection
        # open across it.
        lock_for_update? false
        worker_module_name LumenViae.Rosary.Completion.LocateWorker
      end
    end
  end

  actions do
    defaults [:destroy]

    # Paginated on request, so the data browser at /admin/data pages the
    # table instead of loading it whole. Optional, because the place lookup
    # job reads a single row through it.
    read :read do
      primary? true
      pagination keyset?: true, offset?: true, required?: false, default_limit: 50
    end

    read :in_range do
      description "The completions between two moments, oldest first."

      argument :since, :utc_datetime do
        allow_nil? false
      end

      argument :until, :utc_datetime do
        allow_nil? false
      end

      filter expr(completed_at >= ^arg(:since) and completed_at <= ^arg(:until))
      prepare build(sort: [completed_at: :asc, id: :asc])
    end

    # The dashboard's tallies. Ash has no GROUP BY, so each runs grouped
    # Ecto queries over this table rather than reading every row of the
    # range into Elixir; see the modules.
    action :daily_counts, {:array, :map} do
      description "How many completions fell on each day of a range, in the given zone; days with none are left out."

      argument :since, :utc_datetime, allow_nil?: false
      argument :until, :utc_datetime, allow_nil?: false
      argument :time_zone, :string, allow_nil?: false

      run LumenViae.Rosary.Completion.DailyCounts
    end

    action :place_counts, :map do
      description "Where and on what the completions of a range were prayed: counts by country, city, source and prayed aloud."

      argument :since, :utc_datetime, allow_nil?: false
      argument :until, :utc_datetime, allow_nil?: false

      run LumenViae.Rosary.Completion.PlaceCounts
    end

    action :report_counts, :map do
      description "The console's Completions screen counted by Postgres: by day, hour, set, surface, aloud, country and city, since a moment (or ever) and narrowed by any of set, surface, country and prayed aloud. A nil argument does not narrow."

      argument :since, :utc_datetime
      argument :time_zone, :string, allow_nil?: false
      argument :meditation_set_id, :integer
      argument :source, :string
      argument :country_code, :string
      argument :prayed_aloud, :boolean

      run LumenViae.Rosary.Completion.ReportCounts
    end

    read :report do
      description "The completions the console's Completions screen reports on, newest first: since a moment, and narrowed by any of set, surface, country and whether it was prayed aloud. A nil argument does not narrow."

      argument :since, :utc_datetime
      argument :meditation_set_id, :integer
      argument :source, :string
      argument :country_code, :string
      argument :prayed_aloud, :boolean

      filter expr(
               (is_nil(^arg(:since)) or completed_at >= ^arg(:since)) and
                 (is_nil(^arg(:meditation_set_id)) or
                    meditation_set_id == ^arg(:meditation_set_id)) and
                 (is_nil(^arg(:source)) or source == ^arg(:source)) and
                 (is_nil(^arg(:country_code)) or country_code == ^arg(:country_code)) and
                 (is_nil(^arg(:prayed_aloud)) or prayed_aloud == ^arg(:prayed_aloud))
             )

      prepare build(sort: [completed_at: :desc, id: :desc])
    end

    read :awaiting_place do
      description "Completions the place lookup sweep should ask about: none at all while lookups are switched off."
      # AshOban requires a trigger's read action to support keyset
      # pagination, though the sweep itself reads in full (stream_with).
      pagination keyset?: true, required?: false
      prepare LumenViae.Rosary.Completion.OnlyWhenLocating
    end

    read :recent do
      description "The most recent completions, newest first."

      argument :limit, :integer do
        allow_nil? false
        constraints min: 1
      end

      prepare build(sort: [completed_at: :desc, id: :desc])
      prepare fn query, _context -> Ash.Query.limit(query, query.arguments.limit) end
    end

    action :form_counts, {:array, :map} do
      description "Rosaries finished per day, form and surface over the last `days` days (all time when left out), today included: `[%{date:, form:, source:, count:}]`, oldest day first, with no entry for a combination nobody prayed."

      argument :days, :integer, constraints: [min: 1]

      run LumenViae.Rosary.Completion.FormCounts
    end

    create :record do
      description "Records that somebody finished a Rosary, from the website or the REST API. The surface, the timezone and the locale are whatever the server-side caller reports; the moment and the address are taken by the action itself."
      primary? true

      argument :meditation_set_id, :integer
      argument :form, :string
      argument :category, :string
      argument :app_version, :string
      argument :source, :string
      argument :time_zone, :string
      argument :locale, :string
      argument :prayed_aloud, :boolean

      change HowPrayed
      change set_attribute(:source, arg(:source))
      change set_attribute(:time_zone, arg(:time_zone))
      change set_attribute(:locale, arg(:locale))
      change RateLimit
      change Stamp
      change DiscardTest
    end

    create :record_from_app do
      description "Records a finished Rosary reported by the app over the public write API. The client says how it was prayed - the form, its meditation set or mysteries, whether aloud - and its app version, and nothing else: the surface is read from the request, and a set must be one the public can see."

      argument :meditation_set_id, :integer do
        description "The meditation set prayed. Required unless `form` names another form, or the set is one built into the app: then leave it out and send `form: meditation_set` with the `category`."
      end

      argument :form, :string do
        description "How it was prayed: #{Enum.map_join(CompletionForms.slugs(), ", ", &"`#{&1}`")}. Left out, `#{CompletionForms.default()}`."
      end

      argument :category, :string do
        description "The mysteries prayed: #{Enum.map_join(Categories.slugs(), ", ", &"`#{&1}`")}. For a Rosary without a set."
      end

      argument :app_version, :string do
        description "The app's version, as numbers and dots (`3.1.0`). Any other text is dropped."
      end

      argument :prayed_aloud, :boolean

      # Before anything else, so a crawler is refused before it costs a
      # query or counts against anything.
      validate NotAutomated
      change HowPrayed
      # Which app, iOS or Android, from the user agent.
      change AppSource
      change RateLimit

      # After the limit, in a `before_action`, so that a refused request has
      # not already cost a query to find out whether its set exists, and a
      # request for a set that does not exist spends the budget like any
      # other.
      validate SetIsVisible, before_action?: true
      change Stamp
      change DiscardTest
    end

    action :check_record_from_app, LumenViae.Rosary.Types.CompletionCheck do
      description "Checks a completion as :record_from_app would record it and answers what it would record, writing nothing: no row, no place lookup, nothing spent from the hourly limit. For the production feature check; the apps never call it."

      argument :meditation_set_id, :integer do
        allow_nil? false
      end

      argument :prayed_aloud, :boolean

      run LumenViae.Rosary.Completion.CheckRecord
    end

    update :place do
      description "Attaches a looked-up place to a completion that has already been written."
      accept [:city, :region, :country, :country_code]
    end

    update :add_place do
      description "Looks up a rough place for a completion from its stored network prefix and attaches it. Run by the :locate trigger in the background, never on the request path."
      require_atomic? false
      change LookUpPlace
    end
  end

  # Anybody may record that they finished a Rosary - the website and REST
  # through :record, GraphQL through :record_from_app - behind the crawler
  # check the web layer puts in front of both, and the rate limit both
  # carry. Anybody may also check one without recording it
  # (:check_record_from_app), which writes nothing. Reading the rows back is
  # the admin analytics' alone; so is everything else.
  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end

    policy action([:record, :record_from_app, :check_record_from_app]) do
      authorize_if always()
    end

    # The place lookup job (the :locate trigger) reads the row and writes
    # the place with no actor, after the response has gone, and its hourly
    # sweep reads :awaiting_place the same way. It is let
    # through by AshOban's own check, which matches only the private context
    # AshOban's worker sets: nothing a client sends can set it, so the
    # public cannot reach :add_place, and the job needs no authorize?: false.
    policy [action([:read, :awaiting_place, :add_place]), AshOban.Checks.AshObanInteraction] do
      authorize_if always()
    end
  end

  validations do
    validate one_of(:source, @sources), where: [changing(:source)], message: "is invalid"

    validate one_of(:form, CompletionForms.slugs()),
      where: [changing(:form)],
      message: "is not a form of the Rosary this API knows"

    validate one_of(:category, Categories.slugs()),
      where: [changing(:category)],
      message: "is not a category"
  end

  attributes do
    integer_primary_key :id

    attribute :completed_at, :utc_datetime do
      allow_nil? false
      public? true
    end

    attribute :ip_prefix, :string do
      constraints max_length: 255, trim?: false
    end

    attribute :city, :string do
      constraints max_length: 255, trim?: false
    end

    attribute :region, :string do
      constraints max_length: 255, trim?: false
    end

    attribute :country, :string do
      constraints max_length: 255, trim?: false
    end

    attribute :country_code, :string do
      constraints max_length: 255, trim?: false
    end

    # "web", "ios" or "android": which surface the Rosary was prayed on, so
    # they can be read apart instead of summing into one uninterpretable
    # number.
    attribute :source, :string do
      constraints max_length: 255, trim?: false
    end

    # Client-reported strings arrive from a request body and are stored
    # unread by anything that would sanitise them, so they are bounded here
    # rather than trusted to be the short identifiers they are meant to be.
    attribute :time_zone, :string do
      constraints max_length: 64, trim?: false
    end

    attribute :locale, :string do
      constraints max_length: 32, trim?: false
    end

    attribute :prayed_aloud, :boolean

    # How it was prayed (LumenViae.Rosary.CompletionForms). The database
    # default matters as well as Ash's: the release being replaced keeps
    # inserting rows without this column while a deploy rolls.
    attribute :form, :string do
      allow_nil? false
      default CompletionForms.default()
      constraints max_length: 32, trim?: false
    end

    # Which mysteries, for a Rosary without a set. A set has its own
    # category, so this is nil on every row that carries one.
    attribute :category, :string do
      constraints max_length: 32, trim?: false
    end

    # LumenViae.Rosary.AppVersion's shape, or nil.
    attribute :app_version, :string do
      constraints max_length: 32, trim?: false
    end

    create_timestamp :inserted_at, type: :naive_datetime
  end

  relationships do
    belongs_to :meditation_set, LumenViae.Rosary.MeditationSet do
      attribute_type :integer
      attribute_public? true
    end
  end

  calculations do
    # The double `AT TIME ZONE` is not redundant. `completed_at` is
    # `timestamp without time zone`, and for a naive timestamp Postgres
    # reads `AT TIME ZONE zone` as "this value is already in `zone`" and
    # converts *out* of it - the opposite of what is wanted here, and wrong
    # by the offset rather than merely imprecise. A single conversion
    # therefore filed every Rosary prayed between seven in the evening and
    # midnight Central under the following day, which is a good part of the
    # praying that happens at all.
    #
    # So the value is first stamped as UTC, which is what it is, and only
    # then converted to the reporting zone.
    calculate :local_day,
              :date,
              expr(
                fragment(
                  "date_trunc('day', (? AT TIME ZONE 'UTC') AT TIME ZONE ?)::date",
                  completed_at,
                  ^arg(:time_zone)
                )
              ) do
      description "The calendar day the Rosary was finished on, in the given zone rather than in UTC: a Rosary prayed at nine in the evening in Texas belongs to that evening, not to the next morning. Postgres carries the zone database, so the shift is done there."

      argument :time_zone, :string do
        allow_nil? false
      end
    end
  end
end
