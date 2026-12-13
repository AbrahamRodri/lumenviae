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

  The page opens on three headline figures, each beside the same period
  just before it, and shows one of them in detail at a time (`view` in the
  query string): its days as a chart, its breakdowns as ranked bars, and
  the full tables folded away under them.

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

  # How many pages, sites and campaigns show before "Show all".
  @top 8

  @views [{"Rosaries", "rosaries"}, {"Devotions", "devotions"}, {"Website", "website"}]
  @default_view "rosaries"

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

    view =
      if Enum.any?(@views, fn {_label, value} -> value == params["view"] end),
        do: params["view"],
        else: @default_view

    reload? = socket.assigns[:period] != period or not socket.assigns.loaded?
    socket = assign(socket, period: period, view: view)

    cond do
      not connected?(socket) -> {:noreply, socket}
      reload? -> {:noreply, load(socket)}
      true -> {:noreply, socket}
    end
  end

  @doc "The page's address for a period and a view, defaults left out."
  def page_path(period, view) do
    query =
      [days: period != Period.default() && period, view: view != @default_view && view]
      |> Enum.filter(&elem(&1, 1))

    if query == [], do: ~p"/admin/analytics", else: ~p"/admin/analytics?#{query}"
  end

  defp load(socket) do
    days = Period.days(socket.assigns.period)
    opts = [actor: socket.assigns.current_admin]

    # Twice the period is read, so each headline can stand beside the same
    # number of days just before it. All time has no before.
    wider = days && days * 2
    first = days && Rosary.period(days).first
    current? = fn date -> is_nil(first) or Date.compare(date, first) != :lt end

    {rosaries, rosaries_before} =
      wider |> Rosary.count_rosaries_by_form!(opts) |> Enum.split_with(&current?.(&1.date))

    {devotions, devotions_before} =
      wider |> Rosary.count_devotions_by_event!(opts) |> Enum.split_with(&current?.(&1.date))

    views = Rosary.page_view_report!(days, opts)

    views_before =
      if days do
        Rosary.page_view_report!(wider, opts).by_day
        |> Enum.reject(fn {date, _count} -> current?.(date) end)
        |> Enum.map(&elem(&1, 1))
        |> Enum.sum()
      end

    socket
    |> assign(:loaded?, true)
    |> assign(:previous, %{
      rosaries: days && total(rosaries_before),
      devotions: days && total(devotions_before),
      website: views_before
    })
    |> assign(:rosary_forms, ranked(rosaries, & &1.form, &CompletionForms.label/1))
    |> assign(:rosary_surfaces, ranked(rosaries, & &1.source, &source_label/1))
    |> assign(:devotion_events, ranked(devotions, & &1.event, &DevotionEvents.label/1))
    |> assign(:devotion_surfaces, ranked(devotions, & &1.surface, &source_label/1))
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

  # One dimension as bar rows, most first.
  defp ranked(counts, key, label) do
    counts
    |> by(key)
    |> Enum.map(fn {value, count} -> %{label: label.(value), count: count} end)
    |> Enum.sort_by(&{-&1.count, &1.label})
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

  def views, do: @views
  def top, do: @top

  @doc "A headline's change on the period before; nil when there is none to compare."
  def change(_current, nil), do: nil
  def change(_current, 0), do: nil
  def change(current, previous), do: current - previous

  @doc "The line under a headline: the period before, in words."
  def before_line(nil, _period), do: "Since counting began"
  def before_line(0, _period), do: "Nothing in the period before"
  def before_line(previous, "1"), do: "#{previous} yesterday"
  def before_line(previous, period), do: "#{previous} in the #{before_words(period)} before"

  defp before_words("365"), do: "year"
  defp before_words(period), do: "#{period} days"

  attr :label, :string, required: true
  attr :value, :integer, required: true
  attr :previous, :any, required: true
  attr :period, :string, required: true
  attr :view, :string, required: true
  attr :current, :string, required: true

  # A headline figure that is also the way to its detail.
  defp headline(assigns) do
    assigns = assign(assigns, on?: assigns.view == assigns.current)

    ~H"""
    <.link
      patch={page_path(@period, @view)}
      id={"analytics-view-#{@view}"}
      aria-current={@on? && "true"}
      class={[
        "relative block overflow-hidden rounded-xl border px-5 py-4 transition-all",
        if(@on?,
          do: "bg-admin-surface border-navy shadow-admin-raised",
          else:
            "bg-admin-surface/60 border-admin-hairline hover:bg-admin-surface hover:border-admin-hairline-strong"
        )
      ]}
    >
      <span :if={@on?} class="absolute inset-x-0 top-0 h-1 bg-gold" aria-hidden="true" />
      <p class="text-[0.8125rem] font-medium text-admin-ink-soft">{@label}</p>
      <div class="flex items-baseline gap-2 mt-2">
        <span class="admin-figure">{@value}</span>
        <span
          :if={change(@value, @previous)}
          class={[
            "inline-flex items-center text-xs font-semibold px-1.5 py-0.5 rounded-md",
            if(change(@value, @previous) >= 0,
              do: "bg-positive-surface text-positive-strong",
              else: "bg-danger-surface text-danger-strong"
            )
          ]}
        >
          {if change(@value, @previous) >= 0, do: "+"}{change(@value, @previous)}
        </span>
      </div>
      <p class="text-[0.8125rem] text-admin-ink-soft mt-1.5 truncate">
        {before_line(@previous, @period)}
      </p>
    </.link>
    """
  end

  attr :rows, :list, required: true
  attr :id, :string, required: true
  attr :noun, :string, required: true

  # A ranked list that shows its first few rows, and the rest when asked.
  defp top_list(assigns) do
    {first, rest} = Enum.split(assigns.rows, top())
    assigns = assign(assigns, first: first, rest: rest)

    ~H"""
    <.bar_list rows={@first} />
    <details :if={@rest != []} id={"#{@id}-rest"} class="group mt-1">
      <summary class="order-last admin-btn admin-btn-ghost mt-2 list-none [&::-webkit-details-marker]:hidden group-open:hidden">
        Show all {length(@rows)} {@noun}
      </summary>
      <%!-- The rest keep the scale of the first, so a bar means the same
            length in both halves. --%>
      <.bar_list rows={@rest} peak={hd(@first).count} />
    </details>
    """
  end

  attr :title, :string, required: true
  attr :id, :string, required: true
  slot :inner_block, required: true

  # A full table, folded away until it is asked for.
  defp folded(assigns) do
    ~H"""
    <details
      id={@id}
      class="group bg-admin-surface border border-admin-hairline rounded-xl shadow-admin overflow-hidden"
    >
      <summary class="flex items-center justify-between gap-3 px-5 py-3.5 cursor-pointer select-none list-none text-sm font-medium text-admin-ink hover:bg-admin-sunken [&::-webkit-details-marker]:hidden">
        {@title}
        <span
          class="hero-chevron-down size-4 text-admin-ink-soft transition-transform group-open:rotate-180"
          aria-hidden="true"
        />
      </summary>
      <div class="border-t border-admin-hairline">{render_slot(@inner_block)}</div>
    </details>
    """
  end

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
