defmodule LumenViaeWeb.Components.MysteryPainting do
  @moduledoc """
  The iOS app's old-master paintings for the mysteries and the categories'
  cards, served as static WebP from `priv/static/images/paintings`, the same
  pictures the app bundles. A painting uploaded on a mystery or a card in the
  console wins over these; this is what a page shows until one is.

  The pictures and their credits come from `manifest.json` in that directory,
  read when this module compiles: `mysteries` maps a mystery key
  (`"joyful_1"`) to a painting, `cards` a category to the painting on its
  card (the four Rosaries' first mystery, the Seven Sorrows' Pieta), and
  `paintings` holds each picture's widths and its title, artist and date
  from the app's sourcing notes. Each painting is `<name>-240.webp` (the
  thumbnail for small arches and cards, `scripts/paintings/thumbs.exs`),
  `<name>-480.webp`,
  `<name>-960.webp` (or its full width, when narrower), a 480 pixel
  `<name>.jpg`, `<name>-preview.jpg` (at most 800 pixels) and
  `<name>-share.jpg`, the wide card a shared link shows (1.91:1, at most
  1200 pixels, `scripts/paintings/share_crops.exs`). See
  docs/MYSTERY_PAINTINGS.md.

      <MysteryPainting.picture key="sorrowful_1" sizes="64px" class="..." />
      <MysteryPainting.picture category="glorious" sizes="50vw" class="..." />

  A key with no painting renders nothing.

  A painting given a newer picture in the console, under the same name, is
  drawn from that upload instead, and a mystery or a category hung with
  another painting there shows that one (`LumenViaeWeb.PaintingLibrary`).
  """
  use Phoenix.Component

  alias LumenViae.Rosary.Artwork
  alias LumenViaeWeb.Components.ArtworkPicture
  alias LumenViaeWeb.PaintingLibrary

  @dir Path.expand("../../../priv/static/images/paintings", __DIR__)
  @external_resource Path.join(@dir, "manifest.json")

  @manifest @dir |> Path.join("manifest.json") |> File.read!() |> Jason.decode!()

  @paintings Map.new(@manifest["paintings"], fn p ->
               [[w1, h1], [w2, h2]] = p["widths"]
               [tw, _th] = p["thumb"]
               [pw, ph] = p["preview"]
               [sw, sh] = p["share"]
               base = "/images/paintings/#{p["name"]}"

               credit =
                 [p["title"], p["artist"], p["date"]]
                 |> Enum.reject(&is_nil/1)
                 |> Enum.join(", ")

               alt =
                 case {p["title"], p["artist"]} do
                   {nil, _} -> "A painting of the mystery"
                   {title, nil} -> title
                   {title, artist} -> "#{title}, by #{artist}"
                 end

               {p["name"],
                %{
                  name: p["name"],
                  src: "#{base}.jpg",
                  srcset:
                    "#{base}-240.webp #{tw}w, #{base}-480.webp #{w1}w, #{base}-960.webp #{w2}w",
                  width: w2,
                  height: h2,
                  small: {w1, h1},
                  preview: %{src: "#{base}-preview.jpg", width: pw, height: ph},
                  share: %{src: "#{base}-share.jpg", width: sw, height: sh},
                  title: p["title"],
                  artist: p["artist"],
                  date: p["date"],
                  credit: credit,
                  alt: alt
                }}
             end)

  @mysteries @manifest["mysteries"]
  @cards @manifest["cards"]

  @doc "The painting for a mystery key, such as \"glorious_3\", or nil."
  def for_mystery(key), do: @paintings[@mysteries[key]]

  @doc """
  Whether `picture/1` draws anything for a mystery: a painting uploaded
  and published on its record, or the app's painting for its key.
  """
  def painted?(key, record) do
    (record != nil and Artwork.publishable?(record)) or for_mystery(key) != nil
  end

  @doc "The painting on a category's card, or nil."
  def for_category(slug), do: @paintings[@cards[slug]]

  @doc "A painting by its own name (`\"joyful_nativity\"`, the app's asset name), or nil."
  def for_name(name), do: @paintings[name]

  @doc """
  A painting as a `<picture>`: WebP at three widths, the small JPEG as the
  fallback. Give `key` (a mystery), `category`, or `name` (a painting by
  its asset name, as the Prayers page names them); `class` sets the crop.
  Give `record` (the mystery or card) too where it is at hand: a painting
  uploaded and published on it wins, drawn from its own variants.
  """
  attr :key, :string, default: nil
  attr :category, :string, default: nil
  attr :name, :string, default: nil, doc: "a painting by its asset name"
  attr :record, :any, default: nil, doc: "the mystery or category card, for an uploaded painting"
  attr :sizes, :string, required: true
  attr :class, :any, default: nil
  attr :style, :string, default: nil
  attr :alt, :string, default: nil, doc: "overrides the painting's own description"
  attr :loading, :string, default: "lazy"

  attr :own_crop, :boolean,
    default: false,
    doc:
      "keep `style` over the console's framing while the console hangs the site's own painting " <>
        "(the home page's arch, whose point needs a crop of its own)"

  attr :fetchpriority, :string,
    default: nil,
    doc: "`high` for the painting a page opens on, so a phone fetches it first"

  def picture(%{record: record} = assigns) when not is_nil(record) do
    if Artwork.publishable?(record) do
      ~H"""
      <ArtworkPicture.artwork_picture
        record={@record}
        alt={@alt || @record.image_alt}
        sizes={@sizes}
        class={@class}
        style={"object-position: #{Artwork.object_position(@record.image_focal_x, @record.image_focal_y)}"}
        loading={@loading}
        fetchpriority={@fetchpriority}
      />
      """
    else
      picture(%{assigns | record: nil})
    end
  end

  def picture(assigns) do
    {name, style} = chosen(assigns)

    case PaintingLibrary.replaced(name) do
      nil ->
        static_picture(assign(assigns, painting: for_name(name), style: style))

      record ->
        assigns = assign(assigns, record: record, style: style)

        ~H"""
        <ArtworkPicture.artwork_picture
          record={@record}
          alt={@alt || @record.image_alt}
          sizes={@sizes}
          class={@class}
          style={@style}
          loading={@loading}
          fetchpriority={@fetchpriority}
        />
        """
    end
  end

  # The painting's name and its crop. A mystery or a category hung with
  # another painting in the console shows that one, framed where the
  # console frames it (LumenViaeWeb.PaintingLibrary); a painting named by
  # its asset name is the one asked for.
  defp chosen(%{name: name, style: style}) when is_binary(name), do: {name, style}

  defp chosen(%{key: key} = assigns) when is_binary(key),
    do: assigned("mystery:" <> key, @mysteries[key], assigns.style, own_crop?(assigns))

  defp chosen(%{category: slug} = assigns),
    do: assigned("category:#{slug}", @cards[slug], assigns.style, own_crop?(assigns))

  defp own_crop?(assigns), do: Map.get(assigns, :own_crop, false)

  # The console's focal point is written after the page's own style, so it
  # wins over a crop the page tuned for its own painting. A page that asks
  # for its own crop keeps it while the console hangs that same painting
  # (as iOS's MysteryCategory.heroFocalPoint does); another painting is
  # still framed where the console frames it.
  defp assigned(subject, own, style, own_crop) do
    case PaintingLibrary.assigned(subject) do
      {^own, _x, _y} when own_crop and is_binary(style) ->
        {own, style}

      {name, x, y} ->
        position = "object-position: #{Artwork.object_position(x, y)}"
        {name, Enum.join(Enum.reject([style, position], &is_nil/1), "; ")}

      nil ->
        {own, style}
    end
  end

  @doc """
  Whether the website can draw a painting by its asset name: its own copy,
  or one the console serves under a name it has no copy of.
  """
  def drawable?(name), do: for_name(name) != nil or PaintingLibrary.replaced(name) != nil

  # The credit of the painting the figure draws: the console's newer
  # picture or assigned painting where there is one, else the site's copy.
  defp caption(slug) do
    {name, _style} = chosen(%{category: slug, style: nil})

    case PaintingLibrary.replaced(name) do
      %{} = record ->
        %{title: record.image_title || name, artist: record.image_artist, date: record.image_year}

      nil ->
        for_name(name)
    end
  end

  defp static_picture(assigns) do
    ~H"""
    <picture :if={@painting}>
      <source type="image/webp" srcset={@painting.srcset} sizes={@sizes} />
      <img
        src={@painting.src}
        alt={@alt || @painting.alt}
        width={@painting.width}
        height={@painting.height}
        loading={@loading}
        fetchpriority={@fetchpriority}
        decoding="async"
        class={@class}
        style={@style}
      />
    </picture>
    """
  end

  @doc """
  A category's painting framed, with its credit beneath: the title, the
  artist and the date. For a page that names the painting, as the
  mysteries in Scripture page does.
  """
  attr :category, :string, required: true
  attr :class, :any, default: nil

  def figure(assigns) do
    assigns = assign(assigns, :painting, caption(assigns.category))

    ~H"""
    <figure :if={@painting} class={["painting-figure", @class]}>
      <div class="painting-frame">
        <.picture
          category={@category}
          sizes="(min-width: 768px) 14rem, 11rem"
          class="w-full h-full object-cover"
        />
      </div>
      <figcaption class="painting-figure__caption">
        <span class="painting-figure__title">{@painting.title}</span>
        <span :if={@painting.artist} class="painting-figure__credit">
          {@painting.artist}{if @painting.date, do: ", #{@painting.date}"}
        </span>
      </figcaption>
    </figure>
    """
  end
end
