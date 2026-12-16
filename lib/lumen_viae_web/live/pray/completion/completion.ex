defmodule LumenViaeWeb.Live.Pray.Completion do
  @moduledoc """
  After Complete, the app's end page: the first mystery's painting settling
  into the night, the mark drawing itself, what was prayed, the app's line
  for after praying, the days in a row this browser has prayed (kept in
  this browser only, by the PrayerStreak hook) and the way out, which is
  there from the first frame and never waits on the animation.

  Every milestone's blessing is in the page, hidden; the PrayerStreak hook
  shows the one the streak has just reached, and only on the day's first
  Rosary, as the app does, so it stays rare enough to be special.
  """
  use LumenViaeWeb, :html

  alias LumenViae.Rosary.Categories
  alias LumenViaeWeb.Components.MysteryPainting
  alias LumenViaeWeb.Live.Pray.Sequence

  attr :decades, :list, required: true

  @doc """
  The painting behind the top of the end page: the first mystery's, as the
  opening prayers show. Decorative, and hidden by "Images: Hide" as every
  plate is. It stands outside the page's column so it reaches the edges.
  """
  def painting(%{decades: [first | _]} = assigns) do
    assigns =
      assigns
      |> assign(:first, first)
      |> assign(:shown, MysteryPainting.painted?(first.key, first.mystery))

    ~H"""
    <div :if={@shown} class="prayer-plate finish-painting" aria-hidden="true">
      <MysteryPainting.picture
        key={@first.key}
        record={@first.mystery}
        alt=""
        sizes="100vw"
        loading="eager"
      />
    </div>
    """
  end

  def painting(assigns), do: ~H""

  attr :category, :string, required: true
  attr :storage_key, :string, required: true

  def completion(assigns) do
    assigns =
      assigns
      |> assign(:quote, Sequence.quote_after_praying())
      |> assign(:milestones, Sequence.milestones())

    ~H"""
    <section
      id="prayer-complete"
      phx-hook="PrayerStreak"
      data-key={@storage_key}
      aria-labelledby="prayer-complete-title"
      tabindex="-1"
      class="finish flex-1 flex flex-col items-center text-center pb-8 focus:outline-none"
    >
      <.finish_mark />

      <h2 id="prayer-complete-title" class="mt-7">
        <span class="finish-rise block kicker text-gilt" style="--at: 2.2s">You have prayed</span>
        <span class="finish-title block mt-3 font-display font-semibold text-[1.7rem] md:text-4xl text-ink-light">
          The {Categories.devotion_title(@category)}
        </span>
      </h2>

      <div class="finish-rise mt-4" style="--at: 3.2s">
        <p
          id="prayer-streak"
          phx-update="ignore"
          data-streak
          aria-live="polite"
          class="min-h-6 kicker"
        >
        </p>

        <div id="prayer-milestones" phx-update="ignore" aria-live="polite" class="max-w-sm mx-auto">
          <p
            :for={milestone <- @milestones}
            data-milestone={milestone.days}
            hidden
            class="mt-2 font-garamond italic text-base text-ink-light leading-relaxed"
          >
            {milestone.blessing}
          </p>
        </div>
      </div>

      <div class="finish-rise mt-10" style="--at: 4s">
        <.after_prayer_quote :if={@quote} quote={@quote} />
      </div>

      <div class="flex-1 min-h-10"></div>

      <.link navigate={~p"/"} class="finish-done">Done</.link>

      <.link
        navigate={~p"/mysteries/#{@category}"}
        class="finish-rise mt-3 inline-flex items-center min-h-11 px-4 kicker text-gilt hover:text-gilt-light"
        style="--at: 4.8s"
      >
        Back to the {Categories.devotion_title(@category)}
      </.link>
    </section>
    """
  end

  # The mark, its own art (images/logo/symbol-gold.svg, the same paths),
  # inline so the arch can draw itself and the star arrive after it.
  defp finish_mark(assigns) do
    ~H"""
    <span class="finish-mark" aria-hidden="true">
      <span class="finish-glow"></span>
      <svg xmlns="http://www.w3.org/2000/svg" width="64" height="100" viewBox="0 0 64 100">
        <defs>
          <linearGradient id="finish-lvg" gradientUnits="userSpaceOnUse" x1="0" y1="2" x2="0" y2="96">
            <stop offset="0" stop-color="#F3D89A" /><stop offset="1" stop-color="#E3BC5B" />
          </linearGradient>
        </defs>
        <g transform="translate(-18 3)">
          <path
            class="finish-arch"
            pathLength="1"
            d="M25 94 V48 A50 50 0 0 1 50 4.7 A50 50 0 0 1 75 48 V94"
            fill="none"
            stroke="url(#finish-lvg)"
            stroke-width="6"
            stroke-miterlimit="4"
          />
          <path
            class="finish-star"
            d="M50 18 Q51.7 38.3 63.5 40 Q52.4 42.4 50 91 Q47.6 42.4 36.5 40 Q48.3 38.3 50 18 Z"
            fill="url(#finish-lvg)"
          />
        </g>
      </svg>
    </span>
    """
  end

  attr :quote, :map, required: true

  @doc """
  The line for after praying, with its author under it, except on a quote
  marked `credit_in_credits_only` (Fulton J. Sheen's): that one is credited
  in the app's sources and credits only, and the website has no credits
  page, so it shows the words alone.
  """
  def after_prayer_quote(assigns) do
    ~H"""
    <figure id="after-prayer-quote" class="max-w-[52ch]">
      <blockquote class="font-garamond italic text-xl md:text-2xl text-ink-light leading-relaxed">
        &ldquo;{@quote["text"]}&rdquo;
      </blockquote>
      <figcaption :if={!@quote["credit_in_credits_only"]} class="mt-4 kicker text-ink-muted">
        {@quote["author"]}
      </figcaption>
    </figure>
    """
  end
end
