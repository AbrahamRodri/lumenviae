defmodule SignupWeb.EventLive do
  @moduledoc """
  The event page (design screen 1): what, when, where, the ticket with its
  Add button and stepper, and Continue. When the event is full the ticket
  says so and Continue becomes Join the waitlist; when it is closed there
  is no button at all. An organizer signed in may preview a draft.

  `?src=flyer` (the flyer's QR) is carried on to the registration as its
  source.
  """
  use SignupWeb, :live_view

  alias SignupWeb.Format

  @impl true
  def mount(%{"slug" => slug} = params, _session, socket) do
    event = SignupWeb.Lookup.event!(slug, socket, [:spots_left])

    {:ok,
     socket
     |> assign(:event, event)
     |> assign(:theme, event.theme)
     |> assign(:page_title, event.title)
     |> assign(:src, params["src"])
     |> assign(:qty, 0)}
  end

  @impl true
  def handle_event("add", _params, socket) do
    %{event: event, qty: qty} = socket.assigns
    {:noreply, assign(socket, :qty, min(qty + 1, max_qty(event)))}
  end

  def handle_event("sub", _params, socket) do
    {:noreply, assign(socket, :qty, max(socket.assigns.qty - 1, 0))}
  end

  defp max_qty(event), do: max(min(event.max_per_order, event.spots_left), 1)

  defp register_path(event, qty, src) do
    query = Enum.reject([qty: qty, src: src], fn {_k, v} -> is_nil(v) end)
    ~p"/e/#{event.slug}/register?#{query}"
  end

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns,
        full?: assigns.event.spots_left <= 0,
        open?: assigns.event.status == :open
      )

    ~H"""
    <main class="su-page">
      <.banner event={@event} />
      <.flash_group flash={@flash} />
      <div :if={@event.status == :draft} class="su-flash">
        Preview: this event is a draft, so only organizers can see it.
      </div>
      <div class="su-body">
        <p :if={@event.kicker} class="small muted">{@event.kicker}</p>
        <h1 class="su-mt8" style="margin-top:4px">{@event.title}</h1>

        <div class="su-mt16">{Format.long_date(@event.starts_at)}</div>
        <div class="muted">
          {Format.time_range(@event)}<span :if={@event.checkin_note}> · {@event.checkin_note}</span>
        </div>
        <div :if={@event.venue} class="su-mt12">{@event.venue}</div>
        <div :if={@event.address} class="muted">{@event.address}</div>

        <p :if={@event.description} class="su-rule muted" style="white-space: pre-line">
          {@event.description}
        </p>

        <div class="su-card su-ticket">
          <div>
            <div class="strong">{@event.ticket_label}</div>
            <div class="muted num">
              {Format.price(@event)}<span :if={@event.price_note}>, {@event.price_note}</span>
              ·
              <%= cond do %>
                <% @full? -> %>
                  Sold out
                <% true -> %>
                  {@event.spots_left} of {@event.capacity} left
              <% end %>
            </div>
          </div>
          <%= if @open? and not @full? do %>
            <button :if={@qty == 0} type="button" phx-click="add" class="su-btn su-btn-soft su-btn-sm">
              Add
            </button>
            <div :if={@qty > 0} class="su-stepper">
              <button type="button" phx-click="sub" aria-label="Remove one">&minus;</button>
              <span aria-live="polite">{@qty}</span>
              <button
                type="button"
                phx-click="add"
                aria-label="Add one"
                disabled={@qty >= max_qty(@event)}
              >+</button>
            </div>
          <% end %>
        </div>

        <p :if={@open? and not @full?} class="small muted su-mt12">
          Nothing to pay online. Reserve your spot, then pay by {pay_ways(@event)}.
        </p>
        <p :if={@open? and @full?} class="small muted su-mt12">
          All {@event.capacity} spots are taken. Join the waitlist and we will contact you if one opens. You pay nothing unless you get a spot.
        </p>
        <p :if={@event.status == :closed} class="small muted su-mt12">Registration is closed.</p>

        <div class="su-foot">
          <%= cond do %>
            <% not @open? -> %>
            <% @full? and @event.waitlist_enabled -> %>
              <.link navigate={register_path(@event, nil, @src)} class="su-btn">Join the waitlist</.link>
            <% @full? -> %>
            <% @qty > 0 -> %>
              <.link navigate={register_path(@event, @qty, @src)} class="su-btn">Continue</.link>
            <% true -> %>
              <button type="button" class="su-btn is-off" disabled>Continue</button>
          <% end %>
          <p :if={@event.contact_name && @event.contact_phone} class="small muted center">
            Questions? Text {@event.contact_name} at {@event.contact_phone}
          </p>
        </div>
      </div>
    </main>
    """
  end

  defp pay_ways(event) do
    Enum.map_join(event.payment_methods, " or ", &Format.method_name/1)
  end
end
