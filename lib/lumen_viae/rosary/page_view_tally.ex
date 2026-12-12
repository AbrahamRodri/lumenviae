defmodule LumenViae.Rosary.PageViewTally do
  @moduledoc """
  How many times each page of the website was opened, per day, with the
  site the visitor came from and the campaign tags on the link. A row is a
  number that goes up, not a record of a visit.

  There is no row per view, so nothing ties two views together: no address,
  no cookie, no session and no browser is stored, and the figures cannot
  say how many people there were, only how many pages were opened.

    * `path` is the route's template (`/mysteries/:category/pray`), never
      the address that was asked for, so an id in it is never kept.
    * `referrer_host` is the host of the page that linked here, never its
      path or query. A page of this site is not a referrer.
    * `utm_source`, `utm_medium` and `utm_campaign` are the link's campaign
      tags. `LumenViae.Rosary.PageViewTally.Origin` says what is kept of
      each.

  All four are `""` for none rather than null, because they are part of the
  key the count is kept under, and Postgres does not count two nulls as
  the same.

  Views are counted in memory and written a few seconds later by
  `LumenViae.Rosary.PageViewTally.Buffer`, so no page waits for a write.

  Reach it through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  alias LumenViae.Rosary.PageViewTally

  postgres do
    table "page_view_tallies"
    repo LumenViae.Repo

    migration_types path: :string,
                    referrer_host: :string,
                    utm_source: :string,
                    utm_medium: :string,
                    utm_campaign: :string
  end

  actions do
    defaults [:read]

    create :add_views do
      description "Adds a number of views to a day's count for one page and origin. Run by the buffer, never by a request."
      accept [:day, :path, :referrer_host, :utm_source, :utm_medium, :utm_campaign, :count]
      upsert? true
      upsert_identity :one_count_per_day
      upsert_fields [:count]

      # The row's own count plus the one being inserted.
      change atomic_update(:count, expr(count + upsert_conflict(:count)))
    end

    action :view_report, :map do
      description "Website page views over the last `days` days (all time when left out), today included, counted by day, by page, by referring site and by campaign: `%{total:, by_day: %{date => count}, pages: [%{path:, count:}], referrers: [%{host:, count:}], campaigns: [%{source:, medium:, campaign:, count:}]}`, each list most viewed first. A view is a page opened, not a person."

      argument :days, :integer, constraints: [min: 1]

      run PageViewTally.ViewReport
    end
  end

  # The admin analytics' alone. The buffer writes with authorization off;
  # see there.
  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end
  end

  attributes do
    integer_primary_key :id

    attribute :day, :date, allow_nil?: false

    attribute :path, :string do
      allow_nil? false
      constraints max_length: 255
    end

    attribute :referrer_host, :string do
      allow_nil? false
      default ""
      constraints max_length: 100, allow_empty?: true
    end

    attribute :utm_source, :string do
      allow_nil? false
      default ""
      constraints max_length: 64, allow_empty?: true
    end

    attribute :utm_medium, :string do
      allow_nil? false
      default ""
      constraints max_length: 64, allow_empty?: true
    end

    attribute :utm_campaign, :string do
      allow_nil? false
      default ""
      constraints max_length: 64, allow_empty?: true
    end

    attribute :count, :integer do
      allow_nil? false
      default 1
      constraints min: 1
    end
  end

  identities do
    identity :one_count_per_day, [
      :day,
      :path,
      :referrer_host,
      :utm_source,
      :utm_medium,
      :utm_campaign
    ]
  end
end
