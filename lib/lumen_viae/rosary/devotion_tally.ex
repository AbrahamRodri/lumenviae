defmodule LumenViae.Rosary.DevotionTally do
  @moduledoc """
  How many times each devotion was used, per day, surface and app version.
  A row is a number that goes up, not a record of anybody doing anything.

  There is no row per event, so there is nothing about one to keep: no
  address, no place, no moment more exact than the day, and no identifier
  of any kind. A request adds one to the day's count and leaves nothing
  else behind. The address is used, in memory only, for the hourly limit.

  The day is the reporting zone's (`LumenViae.CentralTime`), the events are
  `LumenViae.Rosary.DevotionEvents`, and the surface is read from the
  request's user agent as a completion's is
  (`LumenViae.Rosary.Completion.AppSource`).

  `app_version` is `""` when the client sent none, rather than null: it is
  part of the key the count is kept under, and Postgres does not count two
  nulls as the same.

  Reach it through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshJsonApi.Resource, AshRateLimiter]

  alias LumenViae.Rosary.Completion.NotAutomated
  alias LumenViae.Rosary.Completion.RateLimit
  alias LumenViae.Rosary.DevotionEvents
  alias LumenViae.Rosary.DevotionTally

  # The answer to a counted event is the event and nothing about the count.
  json_api do
    type "event"
    show_fields [:event]
    derive_filter? false
    derive_sort? false
  end

  postgres do
    table "devotion_tallies"
    repo LumenViae.Repo

    migration_types event: :string, surface: :string, app_version: :string
  end

  rate_limit do
    backend LumenViae.Limits.Backend
  end

  actions do
    defaults [:read, :destroy]

    create :count_from_app do
      description "Adds one to today's count of a devotion, reported by an app over the public API. The client says which devotion and its app version, and nothing else. Nothing is kept about the request but the count."
      upsert? true
      upsert_identity :one_count_per_day
      upsert_fields [:count]

      argument :event, :string do
        allow_nil? false

        description "The devotion: #{Enum.map_join(DevotionEvents.slugs(), ", ", &"`#{&1}`")}. Any other is refused with a 422."
      end

      argument :app_version, :string do
        description "The app's version, as numbers and dots (`3.1.0`). Any other text is dropped."
      end

      # In this order, so a crawler is refused before it costs anything, and
      # an unknown event before it spends any of the address's budget.
      validate {NotAutomated, what: "devotions"}
      validate DevotionTally.EventIsKnown
      change DevotionTally.AddOne
      change {RateLimit, limit: :devotion_event}
      change DevotionTally.DiscardTest
    end

    action :event_counts, {:array, :map} do
      description "How many times each devotion was used, per day and surface, over the last `days` days (all time when left out), today included: `[%{date:, event:, surface:, count:}]`, oldest day first, with no entry for a combination nobody used."

      argument :days, :integer, constraints: [min: 1]

      run DevotionTally.EventCounts
    end
  end

  # Anybody may add one to a count, behind the crawler check and the limit
  # the action carries. Reading the counts is the admin analytics' alone.
  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end

    policy action(:count_from_app) do
      authorize_if always()
    end
  end

  attributes do
    integer_primary_key :id

    attribute :day, :date, allow_nil?: false

    attribute :event, :string do
      allow_nil? false
      public? true
      constraints max_length: 64
    end

    attribute :surface, :string do
      allow_nil? false
      constraints max_length: 16
    end

    attribute :app_version, :string do
      allow_nil? false
      default ""
      constraints max_length: 32, allow_empty?: true
    end

    attribute :count, :integer do
      allow_nil? false
      default 1
    end
  end

  identities do
    identity :one_count_per_day, [:day, :event, :surface, :app_version]
  end
end
