defmodule SignupWeb.RegisterLive do
  @moduledoc """
  Checkout (design screen 2), or the waitlist form (screen 5) when the event
  is full: the person's details, the event's own questions, how they will
  pay, the order line and the unticked mailing-list box.

  Nothing is charged here. Submitting runs `Signup.register/2`, which holds
  a spot or, if the last one went while the form was open, waitlists them;
  either way they land on their ticket page.
  """
  use SignupWeb, :live_view

  alias SignupWeb.Format

  @impl true
  def mount(%{"slug" => slug} = params, _session, socket) do
    event = SignupWeb.Lookup.event!(slug, socket, [:spots_left, :waitlist_count])

    if event.status == :open,
      do: {:ok, checkout(socket, event, params)},
      else: {:ok, push_navigate(socket, to: ~p"/e/#{event.slug}")}
  end

  defp checkout(socket, event, params) do
    full? = event.spots_left <= 0
    qty = if full?, do: 1, else: clamp(params["qty"], event)

    socket
    |> assign(:event, event)
    |> assign(:theme, event.theme)
    |> assign(:page_title, if(full?, do: "Waitlist: ", else: "Register: ") <> event.title)
    |> assign(:full?, full?)
    |> assign(:qty, qty)
    |> assign(:source, if(params["src"] == "flyer", do: "flyer", else: "web"))
    |> assign(:form, to_form(Signup.form_to_register(as: "registration")))
    |> assign(:params, %{"preferred_method" => to_string(List.first(event.payment_methods))})
  end

  defp clamp(value, event) do
    case Integer.parse(to_string(value)) do
      {n, ""} -> n |> max(1) |> min(event.max_per_order) |> min(max(event.spots_left, 1))
      _ -> 1
    end
  end

  @impl true
  def handle_event("validate", %{"registration" => params}, socket) do
    form = AshPhoenix.Form.validate(socket.assigns.form, with_event(params, socket))
    {:noreply, socket |> assign(:form, form) |> assign(:params, params)}
  end

  def handle_event("save", %{"registration" => params}, socket) do
    case AshPhoenix.Form.submit(socket.assigns.form, params: with_event(params, socket)) do
      {:ok, registration} ->
        {:noreply, push_navigate(socket, to: ~p"/t/#{registration.token}")}

      {:error, form} ->
        {:noreply, socket |> assign(:form, form) |> assign(:params, params)}
    end
  end

  defp with_event(params, socket) do
    Map.merge(params, %{
      "event_id" => socket.assigns.event.id,
      "quantity" => socket.assigns.qty,
      "source" => socket.assigns.source
    })
  end

  # Errors on things that have no field of their own on this page.
  defp general_errors(form) do
    form.source
    |> AshPhoenix.Form.errors()
    |> Enum.filter(fn {field, _} ->
      field in [:quantity, :event_id, :answers, :base, :contact_id]
    end)
    |> Enum.map(fn {_field, message} -> message end)
  end

  defp answer(params, key), do: get_in(params, ["answers", key])

  @impl true
  def render(assigns) do
    ~H"""
    <main class="su-page">
      <div class="su-body">
        <.link navigate={~p"/e/#{@event.slug}"} class="su-back">&lsaquo; Back</.link>
        <h1 class="su-mt12">{if @full?, do: "Join the waitlist", else: "Your details"}</h1>
        <p :if={@full?} class="muted su-mt8">
          All {@event.capacity} spots are taken. If one opens, we contact people in the order they joined. You pay nothing unless you get a spot.
        </p>

        <.form for={@form} id="register-form" phx-change="validate" phx-submit="save" class="su-mt16">
          <div :for={msg <- general_errors(@form)} class="su-flash error" style="margin: 0 0 16px">
            {String.capitalize(msg)}.
          </div>

          <div class="su-stack">
            <div class="su-row">
              <.input
                field={@form[:first_name]}
                label="First name"
                autocomplete="given-name"
                required
              />
              <.input field={@form[:last_name]} label="Last name" autocomplete="family-name" required />
            </div>
            <.input
              field={@form[:email]}
              label="Email"
              type="email"
              autocomplete="email"
              inputmode="email"
              required
            />
            <.input field={@form[:phone]} label="Phone" type="tel" autocomplete="tel" inputmode="tel" />
            <label :for={q <- @event.questions} class="su-field">
              <span>{q["label"]}<span :if={!q["required"]} class="su-hint"> (optional)</span></span>
              <input
                type="text"
                name={"registration[answers][#{q["key"]}]"}
                value={answer(@params, q["key"])}
                required={q["required"] == true}
              />
            </label>
          </div>

          <%= if !@full? and @event.payment_methods != [] do %>
            <h2 class="su-mt24">Payment</h2>
            <div class="su-card su-radios su-mt8" role="radiogroup" aria-label="Payment">
              <label :for={method <- @event.payment_methods} class="su-radio">
                <input
                  type="radio"
                  name="registration[preferred_method]"
                  value={method}
                  checked={@params["preferred_method"] == to_string(method)}
                />
                <span>
                  <span style="display:block; font-weight:500">{Format.method_name(method)}</span>
                  <span class="small muted" style="display:block">{method_line(method, @event)}</span>
                </span>
              </label>
            </div>

            <div
              class="su-rule strong"
              style="display:flex; justify-content:space-between; margin-top:24px"
            >
              <span>{@qty} &times; {@event.ticket_label}</span>
              <span class="num">{order_total(@event, @qty)}</span>
            </div>
          <% end %>

          <label class="su-check su-mt16">
            <input type="hidden" name="registration[marketing_opt_in]" value="false" />
            <input
              type="checkbox"
              name="registration[marketing_opt_in]"
              value="true"
              checked={@params["marketing_opt_in"] == "true"}
            />
            {@event.mailing_list_label || "Email me about future events"}
          </label>

          <button type="submit" class="su-btn su-mt24" phx-disable-with="Reserving...">
            {if @full?, do: "Join the waitlist", else: "Reserve my spot"}
          </button>
          <p class="small muted center su-mt12">
            <%= if @full? do %>
              <span :if={@event.waitlist_count > 0}>{waiting(@event.waitlist_count)}</span>
            <% else %>
              Nothing is charged here. Your ticket page opens next; save its link.
            <% end %>
          </p>
        </.form>
      </div>
    </main>
    """
  end

  # Who to pay is on the ticket page only, once the spot is held: nobody
  # should pay for a spot they might still lose to the waitlist.
  defp method_line(:venmo, _event), do: "On Venmo, once your spot is held"

  defp method_line(:cash, event),
    do: event.cash_instructions || "In person, before or at check-in"

  defp order_total(%{price_cents: nil} = event, _qty), do: Format.price(event)
  defp order_total(event, qty), do: Format.money(event.price_cents * qty)

  defp waiting(1), do: "1 person is waiting"
  defp waiting(n), do: "#{n} people are waiting"
end
