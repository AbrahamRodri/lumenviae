defmodule SignupWeb.Organizer.PersonLive do
  @moduledoc """
  One registration (design screen 7): who, what they answered, and the
  buttons an organizer needs: Paid: Venmo, Paid: Cash or Comp for a held
  spot, Undo for a paid one, Move up for the waitlist, Check in, and Cancel.
  """
  use SignupWeb, :live_view

  alias SignupWeb.Format
  alias SignupWeb.Organizer.Shared

  @impl true
  def mount(%{"slug" => slug, "id" => id}, _session, socket) do
    actor = SignupWeb.Host.actor(socket)
    event = Shared.event!(slug, actor, [:spots_left])

    {:ok,
     socket
     |> assign(:noindex, true)
     |> assign(:event, event)
     |> assign(:theme, event.theme)
     |> assign(:registration, Shared.registration!(event, id, actor))
     |> then(&assign(&1, :page_title, name(&1.assigns.registration)))}
  end

  @impl true
  def handle_event("paid", %{"method" => method}, socket) when method in ~w(cash venmo comp) do
    act(socket, &Signup.mark_paid(&1, String.to_existing_atom(method), &2), "Marked paid.")
  end

  def handle_event("unpaid", _params, socket),
    do: act(socket, &Signup.mark_unpaid/2, "Back to held.")

  def handle_event("promote", _params, socket),
    do: act(socket, &Signup.promote_registration/2, "Moved up: the spot is held.")

  def handle_event("cancel", _params, socket),
    do: act(socket, &Signup.cancel_registration/2, "Cancelled. The spot is free.")

  def handle_event("check_in", _params, socket),
    do: act(socket, &Signup.check_in/2, "Checked in.")

  def handle_event("undo_check_in", _params, socket),
    do: act(socket, &Signup.undo_check_in/2, "Check-in undone.")

  defp act(socket, fun, message) do
    actor = SignupWeb.Host.actor(socket)

    {kind, text} =
      case fun.(socket.assigns.registration, actor: actor) do
        {:ok, _} -> {:info, message}
        {:error, error} -> {:error, Shared.error_message(error)}
      end

    # Reloaded either way: an error often means someone else changed it.
    registration =
      Shared.registration!(socket.assigns.event, socket.assigns.registration.id, actor)

    {:noreply, socket |> assign(:registration, registration) |> put_flash(kind, text)}
  end

  defp name(registration),
    do: registration.contact.first_name <> " " <> registration.contact.last_name

  @impl true
  def render(assigns) do
    ~H"""
    <main class="su-page">
      <.flash_group flash={@flash} />
      <div class="su-body">
        <.link navigate={~p"/organize/#{@event.slug}"} class="su-back">&lsaquo; Registrations</.link>
        <h1 class="su-mt12">{name(@registration)}</h1>
        <p class="muted su-mt8">
          <span class="su-code">{@registration.code}</span>
          · <span class={status_class(@registration)}>{status_line(@registration, @event)}</span>
        </p>

        <div class="su-card su-kv su-mt24">
          <div :if={@registration.contact.email}>
            <span>Email</span><span>{@registration.contact.email}</span>
          </div>
          <div :if={@registration.contact.phone}>
            <span>Phone</span><span>{@registration.contact.phone}</span>
          </div>
          <div><span>Tickets</span><span class="num">{@registration.quantity}</span></div>
          <div :if={@registration.amount_cents > 0}>
            <span>Amount</span><span class="num">{Format.money(@registration.amount_cents)}</span>
          </div>
          <div :if={@registration.preferred_method}>
            <span>Said they'd pay</span><span>{Format.method_name(@registration.preferred_method)}</span>
          </div>
          <div :for={q <- @event.questions}>
            <span>{q["label"]}</span><span>{@registration.answers[q["key"]] || "None"}</span>
          </div>
          <div><span>Came from</span><span>{Format.source(@registration.source)}</span></div>
          <div>
            <span>Mailing list</span><span>{if on_list?(@registration.contact), do: "Yes", else: "No"}</span>
          </div>
          <div :if={@registration.paid_by}>
            <span>Marked paid by</span><span>{@registration.paid_by}</span>
          </div>
          <div :if={@registration.checked_in_at}>
            <span>Checked in</span><span>{Format.clock(@registration.checked_in_at, @event)}</span>
          </div>
        </div>

        <%= case @registration.status do %>
          <% :held -> %>
            <div class="su-mt24">
              <p :if={:venmo in @event.payment_methods} class="small muted">
                For Venmo, check the note says {@registration.code}.
              </p>
              <div class="su-row su-mt12">
                <button type="button" class="su-btn" phx-click="paid" phx-value-method="venmo">Paid: Venmo</button>
                <button type="button" class="su-btn" phx-click="paid" phx-value-method="cash">Paid: Cash</button>
              </div>
              <button
                type="button"
                class="su-link small su-mt12"
                phx-click="paid"
                phx-value-method="comp"
              >
                No charge (comp)
              </button>
            </div>
          <% :paid -> %>
            <div class="su-mt24 su-stack">
              <p class="small muted">Their ticket page now shows Paid with the QR code.</p>
              <button
                :if={!@registration.checked_in_at}
                type="button"
                class="su-btn"
                phx-click="check_in"
              >Check in</button>
              <button
                :if={@registration.checked_in_at}
                type="button"
                class="su-btn su-btn-line"
                phx-click="undo_check_in"
              >Undo check-in</button>
              <button
                :if={!@registration.checked_in_at}
                type="button"
                class="su-btn su-btn-line"
                phx-click="unpaid"
              >Undo paid</button>
            </div>
          <% :waitlisted -> %>
            <div class="su-mt24 su-stack">
              <p class="small muted">
                {@event.spots_left} of {@event.capacity} spots free. Moving them up holds a spot and shows them how to pay; tell them by text or email.
              </p>
              <button
                type="button"
                class="su-btn"
                phx-click="promote"
                disabled={@event.spots_left < @registration.quantity}
              >
                Move up from the waitlist
              </button>
            </div>
          <% _ -> %>
        <% end %>

        <div :if={@registration.status in [:held, :paid, :waitlisted]} class="su-rule su-mt24">
          <button
            type="button"
            class="su-btn su-btn-danger"
            phx-click="cancel"
            data-confirm={"Cancel #{name(@registration)}'s registration?"}
          >
            Cancel registration
          </button>
          <p class="small muted su-mt8">Frees the spot for the next person on the waitlist.</p>
        </div>

        <div class="su-foot small muted">
          <a href={url(~p"/t/#{@registration.token}")} target="_blank" rel="noopener">Their ticket page</a>
        </div>
      </div>
    </main>
    """
  end

  defp on_list?(contact),
    do: not is_nil(contact.marketing_opt_in_at) and is_nil(contact.unsubscribed_at)

  defp status_class(%{status: :paid}), do: "su-paid"
  defp status_class(%{status: :held}), do: "su-held"
  defp status_class(_), do: nil

  defp status_line(%{status: :held} = r, event),
    do: "Held since #{Format.day(r.inserted_at, event)} · #{Format.money(r.amount_cents)} due"

  defp status_line(r, _event), do: Format.status(r)
end
