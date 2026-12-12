defmodule LumenViaeWeb.Live.Admin.Analytics do
  @moduledoc """
  What is being prayed, used and read, over one period: Rosaries by form
  and surface, the other devotions, and the website's pages with the sites
  and campaigns that brought readers to them.

  Completions looks closely at the Rosaries alone; this is everything that
  is counted, side by side. Three reads, one per kind of count
  (`Rosary.count_rosaries_by_form!/2`, `Rosary.count_devotions_by_event!/2`
  and `Rosary.page_view_report!/2`), each summed by Postgres per day; this
  page only folds them into rows.

  Every figure is a number of prayers, uses or openings. None is a number
  of people, and none can be made into one.
  """
  use LumenViaeWeb, :live_view

  import LumenViaeWeb.Live.Admin.Dashboard, only: [source_label: 1]

  alias LumenViae.CentralTime
  alias LumenViae.Rosary
  alias LumenViae.Rosary.CompletionForms
  alias LumenViae.Rosary.DevotionEvents
  alias LumenViaeWeb.Live.Admin.Period

  # The day table's length: a month, whatever the period.
  @most_days 31

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Analytics")
     |> assign(:period_options, Period.options())
     |> assign(:loaded?, false)}
  end

  # Read once the socket connects, as on the Completions screen.
  def handle_params(params, _uri, socket) do
    period = if Period.valid?(params["days"]), do: params["days"], else: Period.default()
    socket = assign(socket, :period, period)

    {:noreply, if(connected?(socket), do: load(socket), else: socket)}
  end

  def handle_event("filter", %{"days" => days}, socket) do
    to =
      if days == Period.default() or not Period.valid?(days),
        do: ~p"/admin/analytics",
        else: ~p"/admin/analytics?#{[days: days]}"

    {:noreply, push_patch(socket, to: to)}
  end

  defp load(socket) do
    days = Period.days(socket.assigns.period)
    opts = [actor: socket.assigns.current_admin]

    rosaries = Rosary.count_rosaries_by_form!(days, opts)
    devotions = Rosary.count_devotions_by_event!(days, opts)
    views = Rosary.page_view_report!(days, opts)

    socket
    |> assign(:loaded?, true)
    |> assign(:rosary_total, total(rosaries))
    |> assign(:rosary_days, rosaries |> by(& &1.date) |> series(days))
    |> assign(:rosary_table, cross(rosaries, & &1.form, CompletionForms.slugs()))
    |> assign(:rosaries_by_day, recent_days(rosaries))
    |> assign(:devotion_total, total(devotions))
    |> assign(:devotion_days, devotions |> by(& &1.date) |> series(days))
    |> assign(:devotion_table, devotion_table(devotions))
    |> assign(:views, views)
    |> assign(:view_days, series(views.by_day, days))
  end

  defp total(counts), do: counts |> Enum.map(& &1.count) |> Enum.sum()

  defp by(counts, key),
    do: Enum.reduce(counts, %{}, &Map.update(&2, key.(&1), &1.count, fn n -> n + &1.count end))

  # A dense daily series for the chart, or nil for all time, which has too
  # many days to draw.
  defp series(_by_day, nil), do: nil

  defp series(by_day, days) do
    %{first: first, last: last} = Rosary.period(days)
    Enum.map(Date.range(first, last), &%{date: &1, count: Map.get(by_day, &1, 0)})
  end

  # Rows against surfaces: `%{columns: [surface], rows: [%{key:, counts:,
  # total:}]}`, only what was used, in the vocabulary's order (and anything
  # outside it last).
  defp cross(counts, row_key, order) do
    cells = by(counts, &{row_key.(&1), &1.source})
    surfaces = counts |> Enum.map(& &1.source) |> Enum.uniq() |> Enum.sort_by(&surface_order/1)

    rows =
      for {key, total} <- by(counts, row_key) do
        %{key: key, counts: Enum.map(surfaces, &Map.get(cells, {key, &1}, 0)), total: total}
      end

    %{
      columns: surfaces,
      rows: Enum.sort_by(rows, &(Enum.find_index(order, fn slug -> slug == &1.key end) || 99))
    }
  end

  defp devotion_table(devotions) do
    devotions
    |> Enum.map(&Map.put(&1, :source, &1.surface))
    |> cross(& &1.event, DevotionEvents.slugs())
  end

  defp surface_order(surface),
    do: Enum.find_index(~w(web ios android other), &(&1 == surface)) || 99

  # The latest days with a Rosary, newest first: each day's count by form
  # and by surface.
  defp recent_days(rosaries) do
    rosaries
    |> Enum.group_by(& &1.date)
    |> Enum.sort_by(&elem(&1, 0), {:desc, Date})
    |> Enum.take(@most_days)
    |> Enum.map(fn {date, counts} ->
      %{
        date: date,
        total: total(counts),
        forms: counts |> by(& &1.form) |> listed(&CompletionForms.label/1),
        surfaces: counts |> by(& &1.source) |> listed(&source_label/1)
      }
    end)
  end

  # "Meditation set 4, Guided Rosary 1", most first.
  defp listed(counts, label) do
    counts
    |> Enum.sort_by(fn {key, count} -> {-count, label.(key)} end)
    |> Enum.map_join(", ", fn {key, count} -> "#{label.(key)} #{count}" end)
  end

  @doc "A campaign as one line: its name, or its source when it has none."
  def campaign_label(%{campaign: "", source: ""}), do: "No name"
  def campaign_label(%{campaign: "", source: source}), do: source
  def campaign_label(%{campaign: campaign}), do: campaign

  @doc "Where a campaign's link was, as `source / medium`; nil when it said neither."
  def campaign_place(%{source: source, medium: medium}) do
    case Enum.reject([source, medium], &(&1 == "")) do
      [] -> nil
      parts -> Enum.join(parts, " / ")
    end
  end

  def zone, do: CentralTime.abbreviation(DateTime.utc_now())

  attr :table, :map, required: true
  attr :heading, :string, required: true
  attr :label, :any, required: true, doc: "a function from a row's slug to its name"

  # Counts of something against the surface they came from.
  defp surface_table(assigns) do
    ~H"""
    <div class="overflow-x-auto">
      <table class="admin-table">
        <thead>
          <tr>
            <th>{@heading}</th>
            <th :for={surface <- @table.columns} class="text-right">{source_label(surface)}</th>
            <th class="text-right">Total</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={row <- @table.rows}>
            <td class="font-medium text-admin-ink">{@label.(row.key)}</td>
            <td :for={count <- row.counts} class="text-right text-admin-ink-soft">{count}</td>
            <td class="text-right font-semibold text-admin-ink">{row.total}</td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end
end
