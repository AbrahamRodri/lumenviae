defmodule SignupWeb.TicketLive do
  @moduledoc """
  A registration's own page, at `/t/:token`: the person's record of it,
  since no email is sent yet.

    * Held (design screen 3): how to pay, Venmo with the amount and the code
      for the note, or cash, whichever they chose first.
    * Paid (screen 4): the QR code and the short code for check-in. The QR
      opens the organizer check-in page for this ticket.
    * Waitlisted: their place is kept; no way to pay is shown at all.
    * Cancelled or expired: says so, and who to text.
  """
  use SignupWeb, :live_view

  alias SignupWeb.Format

  @impl true
  def mount(%{"token" => token}, _session, socket) do
    registration =
      case Signup.get_ticket(token) do
        {:ok, registration} -> registration
        {:error, _} -> raise SignupWeb.NotFound, "no ticket"
      end

    event = registration.event

    {:ok,
     socket
     |> assign(:registration, registration)
     |> assign(:event, event)
     |> assign(:theme, event.theme)
     |> assign(:noindex, true)
     |> assign(:page_title, "Your ticket: " <> event.title)}
  end

  @impl true
  def render(%{registration: %{status: :paid}} = assigns) do
    ~H"""
    <main class="su-page">
      <div class="su-body center" style="align-items:center; padding-top:48px">
        <p class="small muted">{@event.title}</p>
        <h1 style="margin-top:4px">
          {@registration.contact.first_name} {@registration.contact.last_name}
        </h1>
        <p class="small su-paid su-mt8">
          {Format.status(@registration)}<span :if={@registration.quantity > 1}> · {Format.tickets(
            @registration.quantity
          )}</span>
        </p>
        <div class="su-card su-qr su-mt32">
          <.qr
            text={url(~p"/organize/#{@event.slug}/check-in/#{@registration.token}")}
            label={"QR code for ticket " <> @registration.code}
          />
          <div class="su-code" style="letter-spacing:1px">{@registration.code}</div>
        </div>
        <div class="su-mt32">{Format.long_date(@event.starts_at)}</div>
        <div class="muted">{checkin_line(@event)}</div>
        <div :if={@event.venue} class="muted">{@event.venue}</div>
        <div class="su-foot small muted" style="gap:8px">
          <p>Show this at check-in. Your name works too.</p>
          <.link navigate={~p"/e/#{@event.slug}"}>Back to the event page</.link>
        </div>
      </div>
    </main>
    """
  end

  def render(%{registration: %{status: :held}} = assigns) do
    assigns =
      assign(assigns,
        venmo?: :venmo in assigns.event.payment_methods,
        cash?: :cash in assigns.event.payment_methods,
        cash_first?: assigns.registration.preferred_method == :cash
      )

    ~H"""
    <main class="su-page">
      <div class="su-body" style="padding-top:40px">
        <h1>Your spot is reserved</h1>
        <p class="muted su-mt8">
          {held_line(@registration)} Save this page: it is your ticket, and it shows your QR code once you have paid.
        </p>

        <%= if @cash_first? and @cash? do %>
          <.cash_block event={@event} registration={@registration} first?={true} />
          <.venmo_block :if={@venmo?} event={@event} registration={@registration} first?={false} />
        <% else %>
          <.venmo_block :if={@venmo?} event={@event} registration={@registration} first?={true} />
          <.cash_block :if={@cash?} event={@event} registration={@registration} first?={not @venmo?} />
        <% end %>

        <.event_block event={@event} />
        <.help event={@event} cancel?={true} />
      </div>
    </main>
    """
  end

  def render(%{registration: %{status: :waitlisted}} = assigns) do
    ~H"""
    <main class="su-page">
      <div class="su-body" style="padding-top:40px">
        <h1>You are on the waitlist</h1>
        <p class="muted su-mt8">
          All {@event.capacity} spots were taken when you registered. If one opens, we contact people in the order they joined. You pay nothing unless you get a spot.
        </p>
        <div class="su-card su-kv su-mt24">
          <div>
            <span>Name</span><span>{@registration.contact.first_name} {@registration.contact.last_name}</span>
          </div>
          <div><span>Tickets</span><span class="num">{@registration.quantity}</span></div>
          <div><span>Your code</span><span class="su-code">{@registration.code}</span></div>
        </div>
        <.event_block event={@event} />
        <.help event={@event} cancel?={false} />
      </div>
    </main>
    """
  end

  def render(assigns) do
    ~H"""
    <main class="su-page">
      <div class="su-body" style="padding-top:40px">
        <h1>This registration was cancelled</h1>
        <p class="muted su-mt8">
          {@registration.code} for {@registration.contact.first_name} {@registration.contact.last_name} no longer holds a spot.
        </p>
        <.event_block event={@event} />
        <.help event={@event} cancel?={false} />
      </div>
    </main>
    """
  end

  attr :event, :map, required: true
  attr :registration, :map, required: true
  attr :first?, :boolean, required: true

  defp venmo_block(assigns) do
    ~H"""
    <div class={if @first?, do: "su-mt32", else: "su-rule su-mt24"}>
      <div style="display:flex; justify-content:space-between; align-items:baseline">
        <h2>Pay by Venmo</h2>
        <span :if={@first?} class="small su-held">Not paid yet</span>
      </div>
      <div class="su-card su-kv su-mt8">
        <div>
          <span>Amount</span><span class="num">{Format.money(@registration.amount_cents)}</span>
        </div>
        <div><span>Send to</span><span>{Format.handle(@event.venmo_handle)}</span></div>
        <div :if={@event.venmo_name}><span>Name shown</span><span>{@event.venmo_name}</span></div>
        <div>
          <span>Note</span>
          <span style="display:flex; align-items:center">
            <span class="su-code">{@registration.code}</span>
            <button
              type="button"
              class="su-btn su-btn-line su-btn-xs"
              style="margin-left:12px"
              onclick={"navigator.clipboard && navigator.clipboard.writeText('#{@registration.code}'); this.textContent='Copied'"}
            >
              Copy
            </button>
          </span>
        </div>
      </div>
      <a
        :if={url = Format.venmo_url(@event, @registration)}
        href={url}
        class={["su-btn su-mt16", not @first? && "su-btn-soft"]}
        rel="noopener"
      >
        Open Venmo
      </a>
      <p class="small muted su-mt12">
        Put the code in the Venmo note so we can match it. Once an organizer marks it paid, this page shows your QR code.
      </p>
    </div>
    """
  end

  attr :event, :map, required: true
  attr :registration, :map, required: true
  attr :first?, :boolean, required: true

  defp cash_block(assigns) do
    ~H"""
    <%= if @first? do %>
      <div class="su-mt32">
        <div style="display:flex; justify-content:space-between; align-items:baseline">
          <h2>Pay cash</h2>
          <span class="small su-held">Not paid yet</span>
        </div>
        <div class="su-card su-kv su-mt8">
          <div>
            <span>Amount</span><span class="num">{Format.money(@registration.amount_cents)}</span>
          </div>
          <div><span>Your code</span><span class="su-code">{@registration.code}</span></div>
        </div>
        <p class="muted su-mt12">
          {@event.cash_instructions || "Bring it in person before the event or at check-in."}
        </p>
      </div>
    <% else %>
      <div class="su-rule su-mt24">
        <span class="strong">Paying cash?</span>
        <span class="muted">
          Bring {Format.money(@registration.amount_cents)}. {@event.cash_instructions ||
            "In person before the event or at check-in."}
        </span>
      </div>
    <% end %>
    """
  end

  attr :event, :map, required: true

  defp event_block(assigns) do
    ~H"""
    <div class="su-rule">
      <div class="strong">{@event.title}</div>
      <div class="muted">{Format.short_date(@event.starts_at)} · {Format.time_range(@event)}</div>
      <div :if={@event.venue} class="muted">{@event.venue}</div>
    </div>
    """
  end

  attr :event, :map, required: true
  attr :cancel?, :boolean, required: true

  defp help(assigns) do
    ~H"""
    <div :if={@event.contact_name && @event.contact_phone} class="su-foot small muted center">
      <p>
        {if @cancel?, do: "Questions or need to cancel?", else: "Questions?"} Text {@event.contact_name} at {@event.contact_phone}.
      </p>
    </div>
    """
  end

  defp held_line(registration) do
    name = registration.contact.first_name <> " " <> registration.contact.last_name

    case registration.quantity do
      1 -> "A spot is held for #{name}."
      n -> "#{n} spots are held for #{name}."
    end
  end

  defp checkin_line(event) do
    [
      event.checkin_note && String.capitalize(event.checkin_note),
      "starts " <> Format.time(event.starts_at)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" · ")
  end
end
