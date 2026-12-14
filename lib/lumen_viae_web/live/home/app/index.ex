defmodule LumenViaeWeb.Live.Home.App.Index do
  @moduledoc """
  The iPhone app's landing page, at `/app`, in the App Store art's style
  (Abraham, 14 Dec 2026): a gold kicker between two rules, a two-line
  headline whose second line is gold italic, a painting dissolving into
  the night behind each part, the four mystery cards in a fan, the five
  authors as gilded holy cards, and the app in a titanium phone.

  Every phone is the app itself: a short silent loop
  (`LumenViaeWeb.Live.Home.App.Clip`). The counts are the library's own,
  read when the page mounts, so they stay true.

  `?lang=es` is the page in Spanish, linked from nowhere yet and kept out
  of search engines until it is. See docs/PUBLIC_SITE.md, "The app page".
  """
  use LumenViaeWeb, :live_view

  alias LumenViae.Rosary
  alias LumenViaeWeb.Live.Home.App.Words
  alias LumenViaeWeb.PageMeta

  import LumenViaeWeb.Live.Home.App.Clip

  @impl true
  def mount(params, _session, socket) do
    lang = if params["lang"] == "es", do: :es, else: :en
    counts = counts(socket.assigns[:current_admin])
    t = Words.for(lang, counts)

    {:ok,
     socket
     |> PageMeta.put("/app",
       title: t.title,
       description: t.description,
       image: %{
         url: PageMeta.absolute_url("/images/app/og-app-midnight.jpg"),
         width: 1200,
         height: 630,
         alt: t.og_alt
       },
       json_ld: [PageMeta.mobile_app()],
       noindex: lang == :es
     )
     |> assign(app_store_url: PageMeta.app_store_url(), lang: lang, t: t)
     # The root layout's <html lang>, so a reader and a search engine know
     # the Spanish page is Spanish.
     |> assign(:html_lang, Atom.to_string(lang))}
  end

  # The library's own counts: what the app carries, read from the documents
  # it is served.
  defp counts(actor) do
    %{
      chants: length(Rosary.get_chant_library!(actor: actor, load: [:chants]).chants),
      prayers: length(Rosary.get_prayer_book!(actor: actor, load: [:prayers]).prayers)
    }
  end

  # The four cards of the fan, left to right, in the App Store art's order.
  defp fan_paintings,
    do: ~w(luminous_transfiguration joyful_annunciation sorrowful_crucifixion glorious_coronation)

  # The painting that dissolves behind a band, and the clip in its phone.
  defp band_painting("aloud"), do: "glorious_ascension"
  defp band_painting("chant"), do: "feast_all_saints"
  defp band_painting("hours"), do: "mass_lamb_of_god"
  defp band_painting("prayers"), do: "mary_virgin_in_prayer"

  defp band_clip("aloud"), do: "c3-beads"
  defp band_clip("chant"), do: "c5-chant"
  defp band_clip("hours"), do: "c6-hours"
  defp band_clip("prayers"), do: "c7-prayers"

  # A small gold label between two hairlines that fade outward.
  attr :text, :string, required: true

  defp kicker(assigns) do
    ~H"""
    <p class="app-c__kicker"><span>{@text}</span></p>
    """
  end

  # A headline in two lines, the second in gold italic.
  attr :title, :any, required: true, doc: "{first line, second line}"

  defp two_lines(assigns) do
    ~H"""
    {elem(@title, 0)} <em>{elem(@title, 1)}</em>
    """
  end

  # A painting behind a part of the page, darkened and dissolving into the
  # night below it. Decoration: it says nothing a reader needs.
  attr :name, :string, required: true
  attr :class, :string, default: nil
  attr :eager, :boolean, default: false

  defp backdrop(assigns) do
    ~H"""
    <div class={["app-c__art", @class]} aria-hidden="true">
      <LumenViaeWeb.Components.MysteryPainting.picture
        name={@name}
        sizes="100vw"
        loading={if @eager, do: "eager", else: "lazy"}
        fetchpriority={if @eager, do: "high"}
        alt=""
      />
    </div>
    """
  end

  # The eight hours of the Office on a gold arc, the hour the phone shows
  # (Terce) lit. Drawn at its own size, so its labels stay 12px; the page
  # shows it only where it fits.
  attr :hours, :list, required: true
  attr :label, :string, required: true

  defp hours_arc(assigns) do
    points =
      for {hour, k} <- Enum.with_index(assigns.hours) do
        t = (k - 3.5) / 3.5

        %{
          hour: hour,
          x: Float.round(340 + t * 300, 1),
          y: Float.round(40 + 44 * t * t, 1),
          lit: k == 3
        }
      end

    assigns = assign(assigns, :points, points)

    ~H"""
    <svg class="app-arc" viewBox="0 0 680 100" width="680" height="100" role="img" aria-label={@label}>
      <path d="M40 84 Q340 -4 640 84" class="app-arc__line" />
      <g :for={p <- @points}>
        <circle :if={p.lit} cx={p.x} cy={p.y} r="11" class="app-arc__glow" />
        <circle
          cx={p.x}
          cy={p.y}
          r={if p.lit, do: 6, else: 4}
          class={["app-arc__dot", p.lit && "is-lit"]}
        />
        <text x={p.x} y={p.y - 16} class={["app-arc__hour", p.lit && "is-lit"]}>{p.hour}</text>
      </g>
    </svg>
    """
  end

  # The download link: Apple's own "Download on the App Store" badge (black,
  # US English; Spanish (Mexico) on the Spanish page, "Descárgalo en el App
  # Store"; from Apple's marketing tools), kept as downloaded. Apple's rules:
  # never recoloured, cropped or given effects, at least 40 px tall, with
  # clear space of a quarter of its height around it.
  attr :href, :string, required: true
  attr :free, :string, required: true

  attr :badge, :map,
    required: true,
    doc: "the badge in the page's language: src, alt, width, height"

  defp app_store_button(assigns) do
    ~H"""
    <div class="app-badge">
      <a href={@href} class="inline-block shrink-0" rel="noopener">
        <img
          src={@badge.src}
          alt={@badge.alt}
          width={@badge.width}
          height={@badge.height}
          class="h-[min(3.5rem,56px)] w-auto"
        />
      </a>
      <span class="app-badge__free">{@free}</span>
    </div>
    """
  end
end
