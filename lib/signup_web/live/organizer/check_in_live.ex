defmodule SignupWeb.Organizer.CheckInLive do
  @moduledoc """
  Check-in (design screen 9), for volunteers on a phone at the door.

    * `/organize/:slug/check-in` - find someone by name or code.
    * `/organize/:slug/check-in/:token` - what a ticket's QR code opens when
      a volunteer scans it with the phone camera: that person, with one
      Check in button.

  Only a paid ticket checks in. A held one shows Paid: Cash first, for
  someone paying at the door.
  """
  use SignupWeb, :live_view

  alias SignupWeb.Format
  alias SignupWeb.Organizer.Shared

  @impl true
  def mount(%{"slug" => slug} = params, _session, socket) do
    actor = SignupWeb.Host.actor(socket)
    event = Shared.event!(slug, actor)

    {:ok,
     socket
     |> assign(:noindex, true)
     |> assign(:event, event)
     |> assign(:theme, event.theme)
     |> assign(:page_title, "Check-in: " <> event.title)
     |> assign(:query, "")
     |> assign(:token, params["token"])
     |> load()}
  end

  defp load(socket) do
    actor = SignupWeb.Host.actor(socket)
    event = Shared.event!(socket.assigns.event.slug, actor, [:spots_taken, :checked_in_spots])
    registrations = Signup.list_registrations!(event.id, actor: actor)

    scanned =
      socket.assigns.token &&
        Enum.find(registrations, &Plug.Crypto.secure_compare(&1.token, socket.assigns.token))

    socket
    |> assign(:event, event)
    |> assign(:registrations, Enum.filter(registrations, &(&1.status in [:held, :paid])))
    |> assign(:scanned, scanned)
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, socket |> assign(:token, params["token"]) |> load()}
  end

  @impl true
  def handle_event("search", %{"q" => query}, socket),
    do: {:noreply, assign(socket, :query, query)}

  def handle_event("check_in", %{"id" => id}, socket), do: act(socket, id, &Signup.check_in/2)
  def handle_event("undo", %{"id" => id}, socket), do: act(socket, id, &Signup.undo_check_in/2)

  def handle_event("cash", %{"id" => id}, socket),
    do: act(socket, id, &Signup.mark_paid(&1, :cash, &2))

  defp act(socket, id, fun) do
    actor = SignupWeb.Host.actor(socket)
    registration = Shared.registration!(socket.assigns.event, id, actor)

    case fun.(registration, actor: actor) do
      {:ok, _} -> {:noreply, load(socket)}
      {:error, error} -> {:noreply, put_flash(socket, :error, Shared.error_message(error))}
    end
  end

  defp results(_registrations, ""), do: []

  defp results(registrations, query) do
    needle = String.downcase(String.trim(query))

    registrations
    |> Enum.filter(fn r ->
      name = String.downcase(r.contact.first_name <> " " <> r.contact.last_name)
      String.contains?(name, needle) or String.contains?(String.downcase(r.code), needle)
    end)
    |> Enum.take(20)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class="su-page">
      <.flash_group flash={@flash} />
      <div class="su-body">
        <.link navigate={~p"/organize/#{@event.slug}"} class="su-back">&lsaquo; Registrations</.link>
        <div style="display:flex; justify-content:space-between; align-items:baseline" class="su-mt12">
          <h1>Check-in</h1>
          <span class="muted num">{@event.checked_in_spots} of {@event.spots_taken} here</span>
        </div>

        <%= if @token do %>
          <.person :if={@scanned} registration={@scanned} event={@event} />
          <p :if={!@scanned} class="su-flash error" style="margin:16px 0 0">
            This ticket is not one of this event's, or it was cancelled.
          </p>
          <.link patch={~p"/organize/#{@event.slug}/check-in"} class="su-btn su-btn-line su-mt16">Find someone else</.link>
        <% else %>
          <form
            id="check-in-search"
            class="su-mt16"
            phx-change="search"
            phx-submit="search"
            role="search"
          >
            <label class="su-field">
              <span class="sr-only">Find by name or code</span>
              <input
                name="q"
                value={@query}
                placeholder="Find by name or code"
                phx-debounce="150"
                autocomplete="off"
                autofocus
              />
            </label>
          </form>
          <p class="small muted su-mt8">Or scan a ticket's QR code with the phone camera.</p>
          <.person :for={r <- results(@registrations, @query)} registration={r} event={@event} />
          <p :if={@query != "" and results(@registrations, @query) == []} class="su-empty">
            Nobody by that name or code.
          </p>
        <% end %>

        <p class="small muted su-foot">
          If a ticket shows Held, take {SignupWeb.Format.price(@event)} per ticket in cash and tap Paid: Cash before checking them in.
        </p>
      </div>
    </main>
    """
  end

  attr :registration, :map, required: true
  attr :event, :map, required: true

  defp person(assigns) do
    ~H"""
    <div class="su-card su-card-pad su-mt16">
      <div class="strong">{@registration.contact.first_name} {@registration.contact.last_name}</div>
      <div class="small muted">
        <span class="su-code">{@registration.code}</span> · <.status registration={@registration} />
        <span :if={@registration.quantity > 1}> · {Format.tickets(@registration.quantity)}</span>
      </div>
      <div :if={answers(@registration, @event) != ""} class="small muted">
        {answers(@registration, @event)}
      </div>
      <%= cond do %>
        <% @registration.status == :held -> %>
          <button
            type="button"
            class="su-btn su-mt12"
            phx-click="cash"
            phx-value-id={@registration.id}
          >
            Paid: Cash ({Format.money(@registration.amount_cents)})
          </button>
        <% @registration.checked_in_at -> %>
          <div class="su-mt12" style="display:flex; justify-content:space-between; align-items:center">
            <span class="su-paid">Checked in at {Format.clock(@registration.checked_in_at, @event)}</span>
            <button
              type="button"
              class="su-btn su-btn-line su-btn-xs"
              phx-click="undo"
              phx-value-id={@registration.id}
            >Undo</button>
          </div>
        <% true -> %>
          <button
            type="button"
            class="su-btn su-mt12"
            phx-click="check_in"
            phx-value-id={@registration.id}
          >Check in</button>
      <% end %>
    </div>
    """
  end

  defp answers(registration, event) do
    event.questions
    |> Enum.map(fn q -> {q["label"], registration.answers[q["key"]]} end)
    |> Enum.reject(fn {_label, value} -> value in [nil, ""] end)
    |> Enum.map_join(" · ", fn {label, value} -> "#{label}: #{value}" end)
  end
end
