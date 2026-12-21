defmodule SignupWeb.Organizer.WalkUpLive do
  @moduledoc """
  Walk-up (design screen 8): add someone standing at the table, usually
  paying cash there and then. Email is optional. After each one the form
  clears and their code shows large, to write on a card if they have no
  email.
  """
  use SignupWeb, :live_view

  alias SignupWeb.Organizer.Shared

  @impl true
  def mount(%{"slug" => slug}, _session, socket) do
    actor = SignupWeb.Host.actor(socket)
    event = Shared.event!(slug, actor, [:spots_left])

    {:ok,
     socket
     |> assign(:noindex, true)
     |> assign(:event, event)
     |> assign(:theme, event.theme)
     |> assign(:page_title, "Walk-up: " <> event.title)
     |> assign(:added, nil)
     |> reset_form()}
  end

  defp reset_form(socket) do
    actor = SignupWeb.Host.actor(socket)

    socket
    |> assign(:form, to_form(Signup.form_to_walk_up(as: "walk_up", actor: actor)))
    |> assign(:params, %{"payment_method" => "cash", "quantity" => "1"})
  end

  @impl true
  def handle_event("validate", %{"walk_up" => params}, socket) do
    form = AshPhoenix.Form.validate(socket.assigns.form, to_attrs(params, socket))
    {:noreply, socket |> assign(:form, form) |> assign(:params, params)}
  end

  def handle_event("save", %{"walk_up" => params}, socket) do
    case AshPhoenix.Form.submit(socket.assigns.form, params: to_attrs(params, socket)) do
      {:ok, registration} ->
        actor = SignupWeb.Host.actor(socket)
        event = Shared.event!(socket.assigns.event.slug, actor, [:spots_left])

        {:noreply,
         socket
         |> assign(:event, event)
         |> assign(:added, %{
           code: registration.code,
           name: params["first_name"] <> " " <> params["last_name"],
           status: registration.status
         })
         |> reset_form()}

      {:error, form} ->
        {:noreply, socket |> assign(:form, form) |> assign(:params, params)}
    end
  end

  defp to_attrs(params, socket) do
    params
    |> Map.put("event_id", socket.assigns.event.id)
    |> Map.update("payment_method", nil, fn
      "later" -> nil
      method -> method
    end)
  end

  defp general_errors(form) do
    form.source
    |> AshPhoenix.Form.errors()
    |> Enum.filter(fn {field, _} -> field in [:quantity, :event_id, :email, :base] end)
    |> Enum.map(fn {_field, message} -> message end)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class="su-page">
      <div class="su-body">
        <.link navigate={~p"/organize/#{@event.slug}"} class="su-back">&lsaquo; Registrations</.link>
        <h1 class="su-mt12">Walk-up</h1>
        <p class="muted su-mt8 num">{@event.spots_left} of {@event.capacity} spots left</p>

        <div :if={@added} class="su-card su-card-pad su-mt16 center" role="status">
          <p class="small muted">
            Added {@added.name}, {if @added.status == :paid, do: "paid", else: "not paid yet"}
          </p>
          <p class="su-code" style="font-size:28px; line-height:36px; margin-top:4px">
            {@added.code}
          </p>
        </div>

        <.form for={@form} id="walk-up-form" phx-change="validate" phx-submit="save" class="su-mt16">
          <div :for={msg <- general_errors(@form)} class="su-flash error" style="margin: 0 0 16px">
            {String.capitalize(msg)}.
          </div>
          <div class="su-stack">
            <div class="su-row">
              <.input field={@form[:first_name]} label="First name" required />
              <.input field={@form[:last_name]} label="Last name" required />
            </div>
            <.input
              field={@form[:email]}
              label="Email"
              hint="(optional)"
              type="email"
              inputmode="email"
            />
            <div class="su-row">
              <.input field={@form[:phone]} label="Phone" type="tel" inputmode="tel" />
              <label class="su-field" style="flex:0 0 96px">
                <span>Tickets</span>
                <input
                  type="number"
                  name="walk_up[quantity]"
                  min="1"
                  max={@event.max_per_order}
                  value={@params["quantity"]}
                />
              </label>
            </div>
            <div class="su-field">
              <span>Paid with</span>
              <div class="su-seg" role="radiogroup" aria-label="Paid with">
                <label :for={
                  {value, label} <- [{"cash", "Cash"}, {"venmo", "Venmo"}, {"later", "Not yet"}]
                }>
                  <input
                    type="radio"
                    name="walk_up[payment_method]"
                    value={value}
                    checked={@params["payment_method"] == value}
                  />
                  {label}
                </label>
              </div>
            </div>
          </div>
          <label class="su-check su-mt16">
            <input type="hidden" name="walk_up[marketing_opt_in]" value="false" />
            <input
              type="checkbox"
              name="walk_up[marketing_opt_in]"
              value="true"
              checked={@params["marketing_opt_in"] == "true"}
            /> Email them about future events
          </label>
          <button type="submit" class="su-btn su-mt24" phx-disable-with="Adding...">
            {if @params["payment_method"] == "later",
              do: "Add and hold a spot",
              else: "Add and mark paid"}
          </button>
          <p class="small muted center su-mt12">No email? Write their code on a card.</p>
        </.form>
      </div>
    </main>
    """
  end
end
