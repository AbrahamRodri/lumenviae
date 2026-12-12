defmodule LumenViae.Rosary.DevotionTally.EventCounts do
  @moduledoc """
  The devotion tallies summed per day, event and surface (over the app
  versions) by Postgres in one grouped query.

  Ash has no GROUP BY, so this is one of the domain's sanctioned Ecto
  queries (docs/ARCHITECTURE.md).
  """
  use Ash.Resource.Actions.Implementation

  import Ecto.Query

  alias LumenViae.Repo
  alias LumenViae.Rosary
  alias LumenViae.Rosary.DevotionTally

  @impl true
  def run(input, _opts, _context) do
    counts =
      from(t in since(input.arguments[:days]),
        group_by: [t.day, t.event, t.surface],
        order_by: [t.day, t.event, t.surface],
        select: %{
          date: t.day,
          event: t.event,
          surface: t.surface,
          count: type(sum(t.count), :integer)
        }
      )
      |> Repo.all()

    {:ok, counts}
  end

  defp since(nil), do: from(t in DevotionTally)

  defp since(days) do
    first = Rosary.period(days).first
    from(t in DevotionTally, where: t.day >= ^first)
  end
end
