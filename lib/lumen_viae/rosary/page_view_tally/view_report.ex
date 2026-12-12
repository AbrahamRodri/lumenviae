defmodule LumenViae.Rosary.PageViewTally.ViewReport do
  @moduledoc """
  The page view tallies summed by day, page, referring site and campaign,
  by Postgres in one grouped query each.

  The lists stop at `@longest`, most viewed first: the tail of a list of
  referrers is noise, and the total says what it adds up to.

  Ash has no GROUP BY, so this is one of the domain's sanctioned Ecto
  queries (docs/ARCHITECTURE.md).
  """
  use Ash.Resource.Actions.Implementation

  import Ecto.Query

  alias LumenViae.Repo
  alias LumenViae.Rosary
  alias LumenViae.Rosary.PageViewTally

  @longest 50

  @impl true
  def run(input, _opts, _context) do
    views = since(input.arguments[:days])

    by_day =
      from(t in views, group_by: t.day, select: {t.day, type(sum(t.count), :integer)})
      |> Repo.all()
      |> Map.new()

    {:ok,
     %{
       total: by_day |> Map.values() |> Enum.sum(),
       by_day: by_day,
       pages:
         from(t in views,
           group_by: t.path,
           order_by: [desc: sum(t.count), asc: t.path],
           limit: @longest,
           select: %{path: t.path, count: type(sum(t.count), :integer)}
         )
         |> Repo.all(),
       referrers:
         from(t in views,
           where: t.referrer_host != "",
           group_by: t.referrer_host,
           order_by: [desc: sum(t.count), asc: t.referrer_host],
           limit: @longest,
           select: %{host: t.referrer_host, count: type(sum(t.count), :integer)}
         )
         |> Repo.all(),
       campaigns:
         from(t in views,
           where: t.utm_source != "" or t.utm_medium != "" or t.utm_campaign != "",
           group_by: [t.utm_source, t.utm_medium, t.utm_campaign],
           order_by: [
             desc: sum(t.count),
             asc: t.utm_source,
             asc: t.utm_medium,
             asc: t.utm_campaign
           ],
           limit: @longest,
           select: %{
             source: t.utm_source,
             medium: t.utm_medium,
             campaign: t.utm_campaign,
             count: type(sum(t.count), :integer)
           }
         )
         |> Repo.all()
     }}
  end

  defp since(nil), do: from(t in PageViewTally)

  defp since(days) do
    first = Rosary.period(days).first
    from(t in PageViewTally, where: t.day >= ^first)
  end
end
