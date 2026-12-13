defmodule LumenViaeWeb.Components.Admin do
  @moduledoc """
  The admin console's design vocabulary: the page shell and navigation, the
  panels and metrics pages are assembled from, badges, filter controls, and
  the two small charts the dashboard draws.

  ## Why this does not look like the site

  The public site is parchment, Cinzel and EB Garamond, and gold rules
  around everything. That is right for a page someone reads a paragraph of
  at a time, and wrong for a console: an admin screen is scanned, not read.
  It wants density, alignment, one type family with tabular figures, and
  colour reserved for status so that a red cell means something. Every gold
  rule that decorates a panel is a rule the eye has to discount before it
  can find the number it came for.

  So the admin keeps navy and gold for the navigation shell and the accent,
  and takes a neutral ground, hairline rules and Work Sans for everything
  else. The tokens live in `assets/css/app.css` under `--color-admin-*`.

  Imported globally via `LumenViaeWeb.html_helpers/0`.
  """
  use Phoenix.Component

  alias LumenViae.Rosary.Categories

  @nav_items [
    %{label: "Dashboard", path: "/admin", key: "dashboard", icon: "hero-squares-2x2"},
    %{
      label: "Meditations",
      path: "/admin/meditations",
      key: "meditations",
      icon: "hero-book-open"
    },
    %{
      label: "Sets",
      path: "/admin/meditation-sets",
      key: "sets",
      icon: "hero-rectangle-stack"
    },
    %{label: "Authors", path: "/admin/authors", key: "authors", icon: "hero-user-circle"},
    %{label: "Mysteries", path: "/admin/mysteries", key: "mysteries", icon: "hero-sparkles"},
    %{
      label: "Prayer Book",
      path: "/admin/prayer-book",
      key: "prayer_book",
      icon: "hero-bookmark-square"
    },
    %{label: "Images", path: "/admin/images", key: "images", icon: "hero-photo"},
    %{
      label: "Completions",
      path: "/admin/completions",
      key: "completions",
      icon: "hero-chart-bar"
    },
    %{
      label: "Analytics",
      path: "/admin/analytics",
      key: "analytics",
      icon: "hero-presentation-chart-line"
    },
    %{
      label: "Spoken Rosary",
      path: "/admin/rosary-audio",
      key: "rosary_audio",
      icon: "hero-speaker-wave"
    },
    %{
      label: "Import CSV",
      path: "/admin/meditations/import",
      key: "import",
      icon: "hero-arrow-up-tray"
    },
    %{label: "System", path: "/admin/system", key: "system", icon: "hero-server-stack"},
    %{label: "Admins", path: "/admin/admins", key: "admins", icon: "hero-users"},
    # Oban Web, which draws its own page, so this item is never the active
    # one.
    %{label: "Jobs", path: "/admin/jobs", key: "jobs", icon: "hero-queue-list"},
    # AshAdmin, a page of its own like Oban Web.
    %{label: "Data", path: "/admin/data", key: "data", icon: "hero-circle-stack"}
  ]

  # The rail's sections, by an item's key. An item no section names (a new
  # screen) lands in the library's, so adding one to `@nav_items` is enough.
  @nav_sections [
    {"Overview", ~w(dashboard analytics completions)},
    {"Library", :rest},
    {"Recording and import", ~w(rosary_audio import)},
    {"Console", ~w(system admins jobs data)}
  ]

  @doc false
  def nav_layout(items \\ @nav_items) do
    named = for {_title, keys} <- @nav_sections, is_list(keys), key <- keys, do: key

    for {title, keys} <- @nav_sections do
      members =
        case keys do
          :rest -> Enum.reject(items, &(&1.key in named))
          keys -> Enum.flat_map(keys, fn key -> Enum.filter(items, &(&1.key == key)) end)
        end

      {title, members}
    end
    |> Enum.reject(fn {_title, members} -> members == [] end)
  end

  @doc """
  Page shell for every admin screen: the navigation rail, flash messages, a
  sticky page header (title, subtitle, actions), and the page body on the
  console canvas.

  `active` marks the current section: one of "dashboard", "meditations",
  "sets", "authors", "mysteries", "images", "rosary_audio", "import", "completions",
  "analytics",
  "system", "admins".
  """
  attr :active, :string, required: true
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :flash, :map, default: %{}
  attr :max_width, :string, default: "max-w-[1600px]"
  slot :actions
  slot :inner_block, required: true

  def admin_page(assigns) do
    sections = nav_layout()

    current =
      Enum.find_value(@nav_items, "Menu", &(&1.key == assigns.active && &1.label))

    assigns = assign(assigns, sections: sections, current: current)

    ~H"""
    <div class="admin-root min-h-screen bg-admin-canvas lg:flex">
      <.admin_rail active={@active} sections={@sections} />
      <.admin_topbar active={@active} sections={@sections} current={@current} />

      <div class="flex-1 min-w-0">
        <LumenViaeWeb.Layouts.flash_group flash={@flash} />

        <header class="lg:sticky lg:top-0 z-20 bg-admin-canvas/95 backdrop-blur border-b border-admin-hairline">
          <div class={[@max_width, "mx-auto px-4 sm:px-6 lg:px-10 py-5"]}>
            <div class="flex flex-wrap items-center justify-between gap-x-6 gap-y-3">
              <div class="min-w-0">
                <h1 class="text-2xl font-semibold text-admin-ink truncate">{@title}</h1>
                <p :if={@subtitle} class="text-admin-ink-soft text-sm mt-1 max-w-3xl">
                  {@subtitle}
                </p>
              </div>
              <div :if={@actions != []} class="flex flex-wrap items-center gap-2">
                {render_slot(@actions)}
              </div>
            </div>
          </div>
        </header>

        <main class={[@max_width, "mx-auto px-4 sm:px-6 lg:px-10 py-6 lg:py-8"]}>
          {render_slot(@inner_block)}
        </main>
      </div>
    </div>
    """
  end

  # The permanent navigation rail, from `lg` up.
  attr :active, :string, required: true
  attr :sections, :list, required: true

  defp admin_rail(assigns) do
    ~H"""
    <%!-- Pinned to the viewport and never taller than it, so the console has
          exactly one scrollbar: the page's. A rail that scrolls with the page
          means chasing the navigation back to the top; a rail with its own
          overflow means two bars racing each other. --%>
    <nav
      aria-label="Console"
      class="hidden lg:flex lg:flex-col w-60 shrink-0 bg-admin-shell sticky top-0 h-[100dvh] max-h-[100dvh] self-start"
    >
      <.link navigate="/admin" class="block px-5 pt-5 pb-4">
        <p class="font-cinzel-decorative text-gold text-[0.9375rem] tracking-[0.18em]">
          LUMEN VIAE
        </p>
        <p class="admin-eyebrow text-white/65 mt-1">Console</p>
      </.link>

      <div class="flex-1 min-h-0 overflow-y-auto px-3 pb-4">
        <.nav_sections active={@active} sections={@sections} />
      </div>

      <div class="px-3 py-3 border-t border-white/10 space-y-0.5">
        <.link navigate="/" class="admin-nav-link">
          <span class="hero-arrow-top-right-on-square size-[1.125rem] shrink-0" aria-hidden="true" />
          View site
        </.link>
        <.logout_form class="admin-nav-link w-full" />
      </div>
    </nav>
    """
  end

  attr :active, :string, required: true
  attr :sections, :list, required: true

  defp nav_sections(assigns) do
    ~H"""
    <div :for={{title, items} <- @sections} class="mt-4 first:mt-0">
      <p class="admin-nav-heading">{title}</p>
      <div class="space-y-0.5">
        <.link
          :for={item <- items}
          navigate={item.path}
          aria-current={@active == item.key && "page"}
          class={["admin-nav-link", @active == item.key && "admin-nav-link-active"]}
        >
          <span class={[item.icon, "size-[1.125rem] shrink-0"]} aria-hidden="true" />
          {item.label}
        </.link>
      </div>
    </div>
    """
  end

  # Below `lg` the rail is a bar naming the screen, with the whole
  # navigation, in its sections, behind the Menu button.
  attr :active, :string, required: true
  attr :sections, :list, required: true
  attr :current, :string, required: true

  defp admin_topbar(assigns) do
    ~H"""
    <nav aria-label="Console" class="lg:hidden sticky top-0 z-30 bg-admin-shell">
      <div class="flex items-center justify-between gap-3 px-4 h-14">
        <.link navigate="/admin" class="font-cinzel-decorative text-gold text-sm tracking-[0.18em]">
          LUMEN VIAE
        </.link>
        <button
          type="button"
          id="admin-menu-button"
          aria-controls="admin-menu"
          aria-expanded="false"
          phx-click={
            Phoenix.LiveView.JS.toggle(to: "#admin-menu")
            |> Phoenix.LiveView.JS.toggle_attribute({"aria-expanded", "true", "false"})
          }
          class="inline-flex items-center gap-2 h-11 px-3 -mr-2 rounded-lg text-sm font-medium text-white hover:bg-white/10"
        >
          {@current} <span class="hero-bars-3 size-5" aria-hidden="true" />
        </button>
      </div>
      <div
        id="admin-menu"
        class="hidden absolute inset-x-0 top-14 max-h-[calc(100dvh-3.5rem)] overflow-y-auto bg-admin-shell border-t border-white/10 px-3 pb-4 shadow-admin-raised"
      >
        <.nav_sections active={@active} sections={@sections} />
        <div class="mt-4 pt-3 border-t border-white/10 space-y-0.5">
          <.link navigate="/" class="admin-nav-link">
            <span class="hero-arrow-top-right-on-square size-[1.125rem] shrink-0" aria-hidden="true" />
            View site
          </.link>
          <.logout_form class="admin-nav-link w-full" />
        </div>
      </div>
    </nav>
    """
  end

  attr :class, :string, required: true

  defp logout_form(assigns) do
    ~H"""
    <form action="/admin/session" method="post">
      <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
      <input type="hidden" name="_method" value="delete" />
      <button type="submit" class={@class}>
        <span class="hero-arrow-left-on-rectangle size-[1.125rem] shrink-0" aria-hidden="true" />
        Log out
      </button>
    </form>
    """
  end

  @doc """
  A titled card. Everything on an admin page that is not a metric or a table
  header sits in one of these.

  `flush` drops the body padding, for a panel whose whole body is a table.
  """
  attr :id, :string, default: nil
  attr :title, :string, default: nil
  attr :description, :string, default: nil
  attr :flush, :boolean, default: false
  attr :class, :string, default: nil
  slot :actions
  slot :inner_block, required: true

  def panel(assigns) do
    ~H"""
    <section
      id={@id}
      class={[
        "bg-admin-surface border border-admin-hairline rounded-xl shadow-admin overflow-hidden",
        @class
      ]}
    >
      <header
        :if={@title || @actions != []}
        class={[
          "flex flex-wrap items-center justify-between gap-x-4 gap-y-2 px-5 pt-4",
          if(@flush, do: "pb-4 border-b border-admin-hairline", else: "pb-1")
        ]}
      >
        <div class="min-w-0">
          <h2 :if={@title} class="text-base font-semibold text-admin-ink">{@title}</h2>
          <p :if={@description} class="text-[0.8125rem] text-admin-ink-soft mt-0.5 max-w-2xl">
            {@description}
          </p>
        </div>
        <div :if={@actions != []} class="flex items-center gap-2">{render_slot(@actions)}</div>
      </header>
      <div class={unless @flush, do: "px-5 pb-5 pt-4"}>{render_slot(@inner_block)}</div>
    </section>
    """
  end

  @doc """
  One figure in a metric row: a label, the number, and either a
  period-on-period delta or a line of context under it.

  Give `navigate` and the whole tile becomes the link to the list it counts,
  which is the only reason to put a number on a dashboard at all.

  `tone` colours the figure: "neutral" (default), "accent" for the one
  figure a screen is actually about, "caution" and "danger" for counts that
  represent work outstanding - and both of those fall back to neutral at
  zero, so a healthy console is monochrome.
  """
  attr :label, :string, required: true
  attr :value, :any, required: true
  attr :hint, :string, default: nil
  attr :navigate, :string, default: nil
  attr :href, :string, default: nil, doc: "an outside page, opened in a new tab"
  attr :tone, :string, default: "neutral"
  attr :delta, :integer, default: nil
  attr :delta_label, :string, default: nil

  def metric(assigns) do
    assigns = assign(assigns, :tone, resolve_tone(assigns.tone, assigns.value))

    ~H"""
    <.maybe_link
      navigate={@navigate}
      href={@href}
      class={[
        "group block bg-admin-surface border border-admin-hairline rounded-xl shadow-admin px-5 py-4",
        (@navigate || @href) &&
          "hover:border-admin-hairline-strong hover:shadow-admin-raised transition-all"
      ]}
    >
      <p class="flex items-center justify-between gap-2 text-[0.8125rem] font-medium text-admin-ink-soft">
        {@label}
        <span
          :if={@navigate || @href}
          class="hero-arrow-up-right size-3.5 text-admin-ink-faint opacity-0 group-hover:opacity-100 transition-opacity"
          aria-hidden="true"
        />
      </p>
      <div class="flex items-baseline gap-2 mt-2">
        <span class={["admin-figure min-w-0 truncate", figure_tone(@tone)]}>{@value}</span>
        <.delta_chip :if={@delta} delta={@delta} />
      </div>
      <p :if={@hint || @delta_label} class="text-[0.8125rem] text-admin-ink-soft mt-1.5 truncate">
        {@hint || @delta_label}
      </p>
    </.maybe_link>
    """
  end

  defp resolve_tone(tone, value) when tone in ["caution", "danger"] do
    if value == 0, do: "positive", else: tone
  end

  defp resolve_tone(tone, _value), do: tone

  defp figure_tone("accent"), do: "text-gold-dark"
  defp figure_tone("caution"), do: "text-caution-strong"
  defp figure_tone("danger"), do: "text-danger-strong"
  defp figure_tone("positive"), do: "text-admin-ink"
  defp figure_tone(_neutral), do: "text-admin-ink"

  attr :delta, :integer, required: true

  defp delta_chip(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-0.5 text-xs font-semibold px-1.5 py-0.5 rounded-md",
      if(@delta > 0,
        do: "bg-positive-surface text-positive-strong",
        else: "bg-danger-surface text-danger-strong"
      )
    ]}>
      {if @delta > 0, do: "+", else: ""}{@delta}
    </span>
    """
  end

  attr :navigate, :string, default: nil
  attr :href, :string, default: nil
  attr :class, :any, default: nil
  slot :inner_block, required: true

  defp maybe_link(assigns) do
    ~H"""
    <%= cond do %>
      <% @navigate -> %>
        <.link navigate={@navigate} class={@class}>{render_slot(@inner_block)}</.link>
      <% @href -> %>
        <.link
          href={@href}
          target={unless String.starts_with?(@href, "#"), do: "_blank"}
          rel="noopener"
          class={@class}
        >
          {render_slot(@inner_block)}
        </.link>
      <% true -> %>
        <div class={@class}>{render_slot(@inner_block)}</div>
    <% end %>
    """
  end

  @doc """
  Inline status pill. Tones: "gold", "navy", "gray", "amber", "red",
  "green", "category" (reads a category slug and prints its label).
  """
  attr :tone, :string, default: "gray"
  attr :title, :string, default: nil
  slot :inner_block, required: true

  def admin_badge(assigns) do
    ~H"""
    <span
      title={@title}
      class={[
        "inline-flex items-center px-2 py-0.5 text-xs font-medium rounded-md",
        "whitespace-nowrap align-middle border",
        badge_classes(@tone)
      ]}
    >
      {render_slot(@inner_block)}
    </span>
    """
  end

  defp badge_classes("gold"), do: "border-gold/40 bg-gold/10 text-gold-dark"
  defp badge_classes("navy"), do: "border-navy/20 bg-navy/5 text-navy"
  defp badge_classes("amber"), do: "border-caution-border bg-caution-surface text-caution-strong"
  defp badge_classes("red"), do: "border-danger-border bg-danger-surface text-danger-strong"

  defp badge_classes("green"),
    do: "border-positive-border bg-positive-surface text-positive-strong"

  defp badge_classes(_gray),
    do: "border-admin-hairline bg-admin-sunken text-admin-ink-soft"

  @doc """
  A meditation category as a badge, so the same slug never renders two ways.
  """
  attr :category, :string, required: true

  def category_badge(assigns) do
    ~H"""
    <.admin_badge tone="navy">{Categories.label(@category)}</.admin_badge>
    """
  end

  @doc """
  Labeled select for filter forms. `options` is a list of {label, value}
  tuples; when `prompt` is given it renders as the blank "all" option.
  """
  attr :name, :string, required: true
  attr :label, :string, required: true
  attr :value, :any, default: nil
  attr :prompt, :string, default: nil
  attr :options, :list, required: true

  def filter_select(assigns) do
    ~H"""
    <div>
      <label class="block text-xs font-medium text-admin-ink-soft mb-1">{@label}</label>
      <select name={@name} class="admin-field">
        <option :if={@prompt} value="" selected={@value in [nil, ""]}>{@prompt}</option>
        <option
          :for={{label, value} <- @options}
          value={value}
          selected={to_string(@value) == to_string(value)}
        >
          {label}
        </option>
      </select>
    </div>
    """
  end

  @doc """
  Labeled debounced text input for filter forms.
  """
  attr :name, :string, required: true
  attr :label, :string, required: true
  attr :value, :string, default: ""
  attr :placeholder, :string, default: ""

  def filter_search(assigns) do
    ~H"""
    <div>
      <label class="block text-xs font-medium text-admin-ink-soft mb-1">{@label}</label>
      <input
        type="text"
        name={@name}
        value={@value}
        placeholder={@placeholder}
        class="admin-field"
        phx-debounce="400"
      />
    </div>
    """
  end

  @doc """
  The bar under a filter form: how many rows are showing, and the way back
  to all of them.
  """
  attr :shown, :integer, required: true
  attr :total, :integer, required: true
  attr :noun, :string, required: true
  attr :filtered, :boolean, required: true
  slot :inner_block

  def filter_summary(assigns) do
    ~H"""
    <div class="flex flex-wrap items-center justify-between gap-2 mt-4 pt-3 border-t border-admin-hairline">
      <p class="text-[0.8125rem] text-admin-ink-soft">
        Showing <span class="font-semibold text-admin-ink">{@shown}</span> of {@total} {@noun}
      </p>
      <div class="flex items-center gap-2">
        {render_slot(@inner_block)}
        <button
          :if={@filtered}
          type="button"
          phx-click="clear_filters"
          class="admin-btn admin-btn-ghost"
        >
          Clear filters
        </button>
      </div>
    </div>
    """
  end

  @doc """
  One labelled control in an admin form: the label, the control itself, and
  an optional line of help under it.

  The control is given as the block so this stays agnostic about whether it
  wraps an input, a textarea, a select or a group of checkboxes - which is
  what keeps every form on the same 6px label gap without a component per
  input type.
  """
  attr :label, :string, required: true
  attr :hint, :string, default: nil
  attr :required, :boolean, default: false
  attr :class, :string, default: nil
  attr :errors, :list, default: []
  slot :inner_block, required: true

  def field(assigns) do
    ~H"""
    <div class={@class}>
      <label class="block text-[0.8125rem] font-medium text-admin-ink mb-1.5">
        {@label}<span :if={@required} class="text-danger ml-0.5" aria-hidden="true">*</span>
      </label>
      {render_slot(@inner_block)}
      <p :if={@hint} class="text-xs text-admin-ink-faint mt-1">{@hint}</p>
      <p :for={error <- @errors} class="text-xs text-danger-strong mt-1">
        {LumenViaeWeb.CoreComponents.translate_error(error)}
      </p>
    </div>
    """
  end

  @doc """
  A standing note at the top of a page: why this record is not behaving the
  way the curator expects, and what to do about it. Tones: "caution",
  "danger", "notice".
  """
  attr :tone, :string, default: "caution"
  slot :inner_block, required: true

  def callout(assigns) do
    ~H"""
    <div class={[
      "flex items-start gap-2.5 rounded-xl border px-4 py-3 mb-5 text-sm",
      callout_classes(@tone)
    ]}>
      <span class={[callout_icon(@tone), "size-4 shrink-0 mt-0.5"]} aria-hidden="true" />
      <div>{render_slot(@inner_block)}</div>
    </div>
    """
  end

  defp callout_classes("danger"),
    do: "border-danger-border bg-danger-surface text-danger-strong"

  defp callout_classes("notice"), do: "border-notice-border bg-notice-surface text-notice"

  defp callout_classes(_caution),
    do: "border-caution-border bg-caution-surface text-caution-strong"

  defp callout_icon("notice"), do: "hero-information-circle"
  defp callout_icon(_warning), do: "hero-exclamation-triangle"

  @doc """
  The row that closes a form: the way back on the left, the commit on the
  right, and a hairline above so it reads as the end of the panel.
  """
  attr :cancel_to, :string, required: true
  attr :cancel_label, :string, default: "Cancel"
  slot :inner_block, required: true

  def form_actions(assigns) do
    ~H"""
    <div class="flex items-center justify-between gap-3 mt-6 pt-4 border-t border-admin-hairline">
      <.link navigate={@cancel_to} class="admin-btn admin-btn-ghost">
        {@cancel_label}
      </.link>
      <div class="flex items-center gap-2">{render_slot(@inner_block)}</div>
    </div>
    """
  end

  @doc """
  Muted empty-state message for lists with no results.
  """
  attr :class, :string, default: nil
  slot :inner_block, required: true

  def empty_state(assigns) do
    ~H"""
    <div class={[
      "rounded-lg bg-admin-sunken py-10 px-6 text-center",
      @class
    ]}>
      <p class="text-sm text-admin-ink-soft max-w-md mx-auto">{render_slot(@inner_block)}</p>
    </div>
    """
  end

  @doc """
  A choice among a few, all in view: the period a page reads over, the
  section of a page being looked at. Each option is a link, so the choice
  lives in the address. `options` is `[{label, value}]`; `to` turns a value
  into the path it patches to.
  """
  attr :options, :list, required: true
  attr :value, :any, required: true
  attr :to, :any, required: true, doc: "a function from an option's value to its path"
  attr :label, :string, required: true, doc: "what is being chosen, for a screen reader"
  attr :id, :string, default: nil

  def segmented(assigns) do
    ~H"""
    <nav id={@id} aria-label={@label} class="admin-seg">
      <.link
        :for={{label, value} <- @options}
        patch={@to.(value)}
        aria-current={to_string(value) == to_string(@value) && "true"}
        class={["admin-seg-item", to_string(value) == to_string(@value) && "admin-seg-item-on"]}
      >
        {label}
      </.link>
    </nav>
    """
  end

  @doc """
  A daily series as a column chart.

  `series` is `[%{date: %Date{}, count: integer}]` oldest first; a point
  may carry its own `label` in place of a date (an hour of the day). Drawn in
  plain HTML and CSS, so it scales to whatever column it lands in with no
  chart library and no client-side work; a column names its day and count
  on hover.
  """
  attr :series, :list, required: true
  attr :height, :integer, default: 140
  attr :noun, :string, default: "completions"

  def day_chart(assigns) do
    counts = Enum.map(assigns.series, & &1.count)
    peak = counts |> Enum.max(fn -> 0 end) |> max(1)
    size = length(assigns.series)

    assigns =
      assign(assigns,
        peak: peak,
        size: size,
        total: Enum.sum(counts),
        dated?: match?([%{date: _} | _], assigns.series),
        middle: Enum.at(assigns.series, div(size, 2))
      )

    ~H"""
    <div
      class="admin-chart"
      role="img"
      aria-label={
        if @dated?, do: "#{@total} #{@noun} over the last #{@size} days", else: "#{@total} #{@noun}"
      }
    >
      <div class="relative ml-8" style={"height: #{@height}px"}>
        <div class="admin-chart-rule top-0"><span>{@peak}</span></div>
        <div :if={@peak > 1} class="admin-chart-rule top-1/2"><span>{div(@peak + 1, 2)}</span></div>
        <div class={["absolute inset-0 flex items-end", if(@size <= 120, do: "gap-[2px]")]}>
          <div
            :for={{point, index} <- Enum.with_index(@series)}
            class="admin-chart-col"
            title={"#{point_label(point, :long)}: #{point.count}"}
          >
            <div
              class={["admin-chart-bar", point.count == 0 && "admin-chart-bar-empty"]}
              style={"height: #{bar_height(point.count, @peak)}%"}
            >
            </div>
            <div class={["admin-chart-tip", tip_side(index, @size)]}>
              <span class="font-semibold">{point.count}</span>
              <span class="text-white/70">{point_label(point, :long)}</span>
            </div>
          </div>
        </div>
      </div>
      <div class="flex justify-between text-xs text-admin-ink-faint ml-8 mt-2 pt-2 border-t border-admin-hairline">
        <span>{@series |> List.first() |> point_label(:short)}</span>
        <span :if={@size > 6}>{point_label(@middle, :short)}</span>
        <span>{@series |> List.last() |> point_label(:short)}</span>
      </div>
    </div>
    """
  end

  # A day with completions always draws something, so a single Rosary on an
  # otherwise empty week is visible rather than rounded away to nothing.
  defp bar_height(0, _peak), do: 1
  defp bar_height(count, peak), do: max(Float.round(count / peak * 100, 2), 3)

  # Which way a column's label opens, so one at either edge stays on the page.
  defp tip_side(index, size) when index < size / 5, do: "left-0"
  defp tip_side(index, size) when index >= size * 4 / 5, do: "right-0"
  defp tip_side(_index, _size), do: "left-1/2 -translate-x-1/2"

  defp point_label(nil, _form), do: ""
  defp point_label(%{label: label}, _form), do: label
  defp point_label(%{date: date}, :long), do: Calendar.strftime(date, "%a, %b %-d")
  defp point_label(%{date: date}, :short), do: Calendar.strftime(date, "%b %-d")

  @doc """
  A ranked list as labelled bars: the shape a "top N by count" answer should
  take, rather than a column of numbers the eye has to compare by reading.
  Each row is one line, its bar drawn behind its name.

  `rows` is `[%{label:, count:, sublabel:, navigate:}]`, highest first.
  `share` adds each row's part of the whole beside its count.
  """
  attr :rows, :list, required: true
  attr :share, :boolean, default: false

  attr :peak, :integer,
    default: nil,
    doc: "the count a full bar stands for, when not the rows' own"

  def bar_list(assigns) do
    counts = Enum.map(assigns.rows, & &1.count)
    peak = assigns.peak || counts |> Enum.max(fn -> 0 end) |> max(1)
    assigns = assign(assigns, peak: peak, total: max(Enum.sum(counts), 1))

    ~H"""
    <ol class="space-y-1">
      <li :for={row <- @rows} class="group relative flex items-center gap-3 min-h-9 px-3 py-1.5">
        <div
          class="absolute inset-y-0 left-0 rounded-md bg-navy/[0.07] group-hover:bg-navy/[0.12] transition-colors"
          style={"width: #{max(row.count / @peak * 100, 1)}%"}
        >
        </div>
        <div class="relative min-w-0 flex-1">
          <.maybe_link
            navigate={row[:navigate]}
            class={[
              "block text-sm text-admin-ink truncate",
              row[:navigate] && "hover:text-navy hover:underline"
            ]}
          >
            {row.label}
          </.maybe_link>
          <p :if={row[:sublabel]} class="text-xs text-admin-ink-soft truncate">{row.sublabel}</p>
        </div>
        <span :if={@share} class="relative text-xs text-admin-ink-soft shrink-0">
          {round(row.count / @total * 100)}%
        </span>
        <span class="relative text-sm font-semibold text-admin-ink shrink-0 min-w-8 text-right">
          {row.count}
        </span>
      </li>
    </ol>
    """
  end
end
