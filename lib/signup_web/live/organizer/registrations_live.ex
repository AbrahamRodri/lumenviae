defmodule SignupWeb.Organizer.RegistrationsLive do
  @moduledoc """
  One event's registrations (design screen 6): the numbers across the top,
  tabs by status, a search over name, email and code, and the table. Held
  rows go straight to Mark paid. The header opens or closes registration
  and links to the event form, the CSV, the flyer, check-in and walk-up.
  """
  use SignupWeb, :live_view

  alias SignupWeb.Format
  alias SignupWeb.Organizer.Shared

  @tabs [
    {"all", "All"},
    {"held", "Not paid"},
    {"paid", "Paid"},
    {"waitlisted", "Waitlist"},
    {"cancelled", "Cancelled"}
  ]

  @impl true
  def mount(%{"slug" => slug}, _session, socket) do
    {:ok,
     socket
     |> assign(:noindex, true)
     |> assign(:slug, slug)
     |> assign(:tab, "all")
     |> assign(:query, "")
     |> load()}
  end

  defp load(socket) do
    actor = SignupWeb.Host.actor(socket)
    event = Shared.event!(socket.assigns.slug, actor, Shared.stat_loads())
    registrations = Signup.list_registrations!(event.id, actor: actor)

    socket
    |> assign(:event, event)
    |> assign(:theme, event.theme)
    |> assign(:page_title, event.title <> " registrations")
    |> assign(:registrations, registrations)
  end

  @impl true
  def handle_event("tab", %{"tab" => tab}, socket), do: {:noreply, assign(socket, :tab, tab)}

  def handle_event("search", %{"q" => query}, socket),
    do: {:noreply, assign(socket, :query, query)}

  def handle_event("status", %{"status" => status}, socket)
      when status in ~w(draft open closed archived) do
    actor = SignupWeb.Host.actor(socket)

    case Signup.set_event_status(socket.assigns.event, String.to_existing_atom(status),
           actor: actor
         ) do
      {:ok, _event} ->
        {:noreply, socket |> load() |> put_flash(:info, status_flash(status))}

      {:error, error} ->
        {:noreply, put_flash(socket, :error, Shared.error_message(error))}
    end
  end

  defp status_flash("open"), do: "Registration is open."
  defp status_flash("closed"), do: "Registration is closed. The page still shows."
  defp status_flash("draft"), do: "Back to draft. Only organizers can see the page."
  defp status_flash("archived"), do: "Archived."

  defp visible(registrations, tab, query) do
    registrations
    |> Enum.filter(fn r ->
      case tab do
        "all" -> r.status not in [:cancelled, :expired]
        status -> to_string(r.status) == status
      end
    end)
    |> Enum.filter(&matches?(&1, query))
  end

  defp matches?(_registration, ""), do: true

  defp matches?(registration, query) do
    needle = String.downcase(String.trim(query))
    contact = registration.contact

    [contact.first_name <> " " <> contact.last_name, to_string(contact.email), registration.code]
    |> Enum.any?(&String.contains?(String.downcase(&1), needle))
  end

  defp count(registrations, "all"),
    do: Enum.count(registrations, &(&1.status not in [:cancelled, :expired]))

  defp count(registrations, status),
    do: Enum.count(registrations, &(to_string(&1.status) == status))

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns,
        tabs: @tabs,
        rows: visible(assigns.registrations, assigns.tab, assigns.query)
      )

    ~H"""
    <main class="su-wide">
      <.flash_group flash={@flash} />
      <div class="su-crumbs"><.link navigate={~p"/organize"}>Events</.link> / {@event.title}</div>
      <div class="su-head">
        <div>
          <h1>{Format.wordmark(@event) |> String.capitalize()}</h1>
          <p class="muted">
            {Format.long_date(@event.starts_at)}<span :if={@event.venue}> · {@event.venue}</span>
            · {Shared.status_name(@event.status)}
          </p>
        </div>
        <div class="su-actions">
          <.link navigate={~p"/organize/#{@event.slug}/edit"} class="su-btn su-btn-line su-btn-sm">Edit event</.link>
          <a href={~p"/organize/#{@event.slug}/export.csv"} class="su-btn su-btn-line su-btn-sm">Export CSV</a>
          <a href={~p"/organize/#{@event.slug}/flyer"} class="su-btn su-btn-line su-btn-sm">Flyer</a>
          <.link navigate={~p"/e/#{@event.slug}"} class="su-btn su-btn-line su-btn-sm">Event page</.link>
          <.link navigate={~p"/organize/#{@event.slug}/check-in"} class="su-btn su-btn-line su-btn-sm">Check-in</.link>
          <.link navigate={~p"/organize/#{@event.slug}/walk-up"} class="su-btn su-btn-sm">Add walk-up</.link>
        </div>
      </div>

      <div class="su-card su-stats">
        <div>
          <div class="small muted">Spots taken</div><div class="su-stat">
            {@event.spots_taken}<span>of {@event.capacity}</span>
          </div>
        </div>
        <div>
          <div class="small muted">Paid</div>
          <div class="su-stat">
            {@event.paid_spots}<span>{@event.cash_spots} cash · {@event.venmo_spots} Venmo</span>
          </div>
        </div>
        <div>
          <div class="small muted">Held, not paid</div><div class="su-stat">{@event.held_spots}</div>
        </div>
        <div>
          <div class="small muted">Collected</div><div class="su-stat">
            {Format.money(@event.collected_cents)}
          </div>
        </div>
        <div>
          <div class="small muted">Waitlist</div><div class="su-stat">{@event.waitlist_spots}</div>
        </div>
      </div>

      <div class="su-mt16" style="display:flex; gap:8px; align-items:center; flex-wrap:wrap">
        <button
          :if={@event.status != :open}
          type="button"
          class="su-btn su-btn-sm"
          phx-click="status"
          phx-value-status="open"
        >
          Open registration
        </button>
        <button
          :if={@event.status == :open}
          type="button"
          class="su-btn su-btn-line su-btn-sm"
          phx-click="status"
          phx-value-status="closed"
          data-confirm="Close registration? The page stays up but nobody can register."
        >
          Close registration
        </button>
        <button
          :if={@event.status == :closed}
          type="button"
          class="su-btn su-btn-line su-btn-sm"
          phx-click="status"
          phx-value-status="draft"
        >
          Back to draft
        </button>
        <span :if={@event.status == :draft} class="small muted">
          Open registration needs a price, and a Venmo handle if Venmo is offered.
        </span>
      </div>

      <div class="su-card su-mt16">
        <div class="su-tablebar">
          <div class="su-tabs" role="tablist">
            <button
              :for={{key, label} <- @tabs}
              type="button"
              role="tab"
              aria-selected={to_string(@tab == key)}
              class={@tab == key && "on"}
              phx-click="tab"
              phx-value-tab={key}
            >
              {label}<span>{count(@registrations, key)}</span>
            </button>
          </div>
          <form
            id="registration-search"
            class="su-search"
            phx-change="search"
            phx-submit="search"
            role="search"
          >
            <label for="q" class="sr-only">Search</label>
            <input
              id="q"
              name="q"
              value={@query}
              placeholder="Search name, email or code"
              phx-debounce="150"
              autocomplete="off"
            />
          </form>
        </div>
        <table :if={@rows != []} class="su-table">
          <thead>
            <tr>
              <th scope="col">Name</th>
              <th scope="col">Code</th>
              <th scope="col">Status</th>
              <th scope="col" class="hide-sm">Tickets</th>
              <th scope="col" class="hide-sm">Registered</th>
              <th scope="col" class="hide-sm">Source</th>
              <th scope="col" class="right"><span class="sr-only">Action</span></th>
            </tr>
          </thead>
          <tbody>
            <tr :for={r <- @rows}>
              <th scope="row">
                <div>{r.contact.first_name} {r.contact.last_name}</div>
                <div class="small muted">{r.contact.email || r.contact.phone}</div>
              </th>
              <td class="su-code">{r.code}</td>
              <td><.status registration={r} /></td>
              <td class="hide-sm num">{r.quantity}</td>
              <td class="hide-sm">{Format.day(r.inserted_at, @event)}</td>
              <td class="hide-sm">{Format.source(r.source)}</td>
              <td class="right">
                <.link navigate={~p"/organize/#{@event.slug}/r/#{r.id}"}>
                  {if r.status == :held, do: "Mark paid", else: "Open"}
                </.link>
              </td>
            </tr>
          </tbody>
        </table>
        <p :if={@rows == []} class="su-empty">No registrations here yet.</p>
      </div>
      <p class="small muted su-mt12">
        Held spots count toward the {@event.capacity}. Venmo payments are matched by the code in the note.
      </p>
    </main>
    """
  end
end
