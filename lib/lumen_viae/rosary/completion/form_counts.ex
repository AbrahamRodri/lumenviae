defmodule LumenViae.Rosary.Completion.FormCounts do
  @moduledoc """
  Rosaries per day, form and surface, counted by Postgres in one grouped
  query: `[%{date:, form:, source:, count:}]`, oldest day first, with no
  entry for a combination nobody prayed. `source` is `nil` on rows from
  before surfaces were recorded.

  Ash has no GROUP BY, so this is one of the domain's sanctioned Ecto
  queries (docs/ARCHITECTURE.md). The day is bucketed exactly as
  `Completion`'s `local_day` calculation buckets it; see the comment there
  for why the zone is applied twice.
  """
  use Ash.Resource.Actions.Implementation

  import Ecto.Query

  alias LumenViae.Repo
  alias LumenViae.Rosary
  alias LumenViae.Rosary.Completion

  @impl true
  def run(input, _opts, _context) do
    zone = Rosary.reporting_time_zone()

    days =
      from(c in since(input.arguments[:days]),
        select: %{
          form: c.form,
          source: c.source,
          day:
            fragment(
              "date_trunc('day', (? AT TIME ZONE 'UTC') AT TIME ZONE ?)::date",
              c.completed_at,
              ^zone
            )
        }
      )

    counts =
      from(d in subquery(days),
        group_by: [d.day, d.form, d.source],
        order_by: [d.day, d.form, d.source],
        select: %{date: d.day, form: d.form, source: d.source, count: count()}
      )
      |> Repo.all()

    {:ok, counts}
  end

  defp since(nil), do: from(c in Completion)

  defp since(days) do
    since = Rosary.period(days).since
    from(c in Completion, where: c.completed_at >= ^since)
  end
end
