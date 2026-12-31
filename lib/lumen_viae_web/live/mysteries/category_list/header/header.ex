defmodule LumenViaeWeb.Live.Mysteries.CategoryList.Header do
  @moduledoc """
  The category page's head (its painting beside the name, the days
  it is prayed), as the app heads a pushed page. The mysteries
  themselves are not listed here: the page is for choosing how to pray
  them, and the meditations follow the head at once.
  """
  use LumenViaeWeb, :html

  alias LumenViaeWeb.Components.MysteryPainting

  attr :category, :string, required: true
  attr :title, :string, required: true
  attr :subtitle, :string, required: true
  attr :days, :string, required: true
  attr :painting, :map, default: nil, doc: "the uploaded painting, or nil for the app's own"

  def category_hero(assigns) do
    ~H"""
    <section
      class="category-hero border-b border-[rgba(227,188,91,0.15)]"
      aria-labelledby="category-heading"
    >
      <%!-- As the app heads a pushed page: the picture beside the title in
            Cinzel, the days in tracked gold capitals; above the title at a
            large text size (see .category-hero in app.css). --%>
      <div class="category-hero__head max-w-5xl mx-auto px-4 sm:px-8 py-5 md:py-10 grid gap-4 sm:gap-6 md:gap-10 items-center">
        <.arch_frame
          :if={@painting}
          src={@painting.src}
          alt={@painting.alt}
          fetchpriority="high"
          class="w-full category-rise"
          img_class={focal_class(@category)}
        />
        <div :if={!@painting} class="painting-frame category-rise">
          <MysteryPainting.picture
            category={@category}
            sizes="(min-width: 768px) 160px, (min-width: 640px) 112px, 72px"
            loading="eager"
            fetchpriority="high"
            class="w-full h-full object-cover"
          />
        </div>

        <div class="min-w-0">
          <p class="kicker hidden sm:block mb-1">The Holy Rosary</p>
          <h1
            id="category-heading"
            class="font-display text-[1.5rem] sm:text-4xl md:text-5xl text-ink-light leading-[1.1] break-words mb-1 sm:mb-2"
          >
            {@title}
          </h1>
          <p class="hidden sm:block font-garamond italic text-lg text-ink-muted mb-1">{@subtitle}</p>
          <p class="kicker" data-role="days">
            <span class="sr-only">Prayed on </span>{@days}
          </p>
        </div>
      </div>
    </section>
    """
  end

  # The part of the painting kept in view, as the app's card keeps it
  # (Categories.card_focal_point/1). Literal classes, so Tailwind sees them.
  defp focal_class("glorious"), do: "object-[50%_22%]"
  defp focal_class("seven_sorrows"), do: "object-[50%_30%]"
  defp focal_class(_category), do: "object-center"
end
