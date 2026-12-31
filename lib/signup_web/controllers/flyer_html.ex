defmodule SignupWeb.Organizer.FlyerHTML do
  @moduledoc false
  use SignupWeb, :html

  alias SignupWeb.Format

  def show(assigns) do
    ~H"""
    <div class="su-print-bar">
      <a href={~p"/organize/#{@event.slug}"}>&lsaquo; Registrations</a>
      <button type="button" class="su-btn su-btn-sm" onclick="window.print()">Print or save as PDF</button>
    </div>
    <article class="su-flyer">
      <div :if={@event.kicker} class="kicker">{@event.kicker}</div>
      <h1 class="word">{Format.wordmark(@event)}</h1>
      <div :if={title_rest(@event)} class="tag">{title_rest(@event)}</div>
      <div :if={@event.tagline} class="sub">{@event.tagline}</div>
      <div :if={@event.flyer_quote} class="quote">&ldquo;{@event.flyer_quote}&rdquo;</div>
      <div :if={@event.flyer_quote_ref} class="ref">{@event.flyer_quote_ref}</div>

      <div class="grid">
        <div class="facts">
          <div>
            <div class="label">When</div>
            <div class="fact">
              {Format.long_date(@event.starts_at)}<br />{Format.time_range(@event)}
            </div>
          </div>
          <div :if={@event.venue}>
            <div class="label">Where</div>
            <div class="fact">{@event.venue}<br :if={@event.address} />{@event.address}</div>
          </div>
          <div>
            <div class="label">Cost</div>
            <div class="fact">
              {Format.price(@event)}<span :if={@event.price_note}>, {@event.price_note}</span><br />
              Limited to {@event.capacity} people
            </div>
          </div>
        </div>
        <div class="qr">
          <.qr text={@qr_url} label={"QR code to register at " <> @short_url} color="#1A1410" />
          <div class="scan">SCAN TO REGISTER</div>
          <div class="url">{@short_url}</div>
        </div>
      </div>

      <div class="bottom">
        <span :if={@event.description} style="white-space: pre-line">{@event.description}<br /></span>
        <span :if={@event.hosted_by}>Hosted by {@event.hosted_by} · </span>Pay by {pay_ways(@event)} after you register
      </div>
    </article>
    """
  end

  # "Unveiled: Intimacy with Jesus" -> "Intimacy with Jesus", under the banner word.
  defp title_rest(event) do
    case String.split(event.title, ":", parts: 2) do
      [_word, rest] -> String.trim(rest)
      _ -> nil
    end
  end

  defp pay_ways(event) do
    Enum.map_join(event.payment_methods, " or ", &pay_way/1)
  end

  defp pay_way(:cash), do: "cash"
  defp pay_way(method), do: Format.method_name(method)
end
