defmodule SignupWeb.Organizer.EventFormLive do
  @moduledoc """
  Create or edit an event. A few fields are written for people and turned
  into the event's own before they reach the form (`to_attrs/1`): the price
  in dollars, the times from the browser's date-time picker, the ways to
  pay as checkboxes, and the extra questions as one label per line, a
  trailing `*` marking one required.

  Opening and closing registration are buttons on the registrations page,
  not fields here.
  """
  use SignupWeb, :live_view

  alias SignupWeb.Organizer.Shared

  @impl true
  def mount(params, _session, socket) do
    actor = SignupWeb.Host.actor(socket)

    {event, form} =
      case socket.assigns.live_action do
        :new ->
          {nil, Signup.form_to_create_event(as: "event", actor: actor)}

        :edit ->
          event = Shared.event!(params["slug"], actor)
          {event, Signup.form_to_update_event(event, as: "event", actor: actor)}
      end

    {:ok,
     socket
     |> assign(:noindex, true)
     |> assign(:event, event)
     |> assign(:theme, event && event.theme)
     |> assign(:page_title, if(event, do: "Edit " <> event.title, else: "New event"))
     |> assign(:form, to_form(form))
     |> assign(:params, from_event(event))}
  end

  @impl true
  def handle_event("validate", %{"event" => params}, socket) do
    form = AshPhoenix.Form.validate(socket.assigns.form, to_attrs(params))
    {:noreply, socket |> assign(:form, form) |> assign(:params, params)}
  end

  def handle_event("save", %{"event" => params}, socket) do
    case AshPhoenix.Form.submit(socket.assigns.form, params: to_attrs(params)) do
      {:ok, event} ->
        {:noreply,
         socket
         |> put_flash(:info, "Saved.")
         |> push_navigate(to: ~p"/organize/#{event.slug}")}

      {:error, form} ->
        {:noreply, socket |> assign(:form, form) |> assign(:params, params)}
    end
  end

  @plain ~w(slug title kicker wordmark tagline description hosted_by timezone checkin_note venue address
            capacity max_per_order price_note ticket_label venmo_handle venmo_name cash_instructions contact_name
            contact_phone code_prefix flyer_quote flyer_quote_ref mailing_list_label theme)

  @doc false
  def to_attrs(params) do
    params
    |> Map.take(@plain)
    |> Map.put("starts_at", naive(params["starts_at"]))
    |> Map.put("ends_at", naive(params["ends_at"]))
    |> Map.put("price_cents", cents(params["price"]))
    |> Map.put(
      "payment_methods",
      Enum.filter(["venmo", "cash"], &(params["pay_" <> &1] == "true"))
    )
    |> Map.put("waitlist_enabled", params["waitlist_enabled"] == "true")
    |> Map.put("questions", questions(params["questions"]))
    |> Map.update("venmo_handle", nil, &(&1 && String.trim_leading(String.trim(&1), "@")))
  end

  defp naive(nil), do: nil
  defp naive(""), do: nil
  defp naive(<<_::binary-size(16)>> = minutes), do: minutes <> ":00"
  defp naive(value), do: value

  defp cents(nil), do: nil

  defp cents(dollars) do
    case Float.parse(String.trim(String.replace(dollars, "$", ""))) do
      {amount, ""} -> round(amount * 100)
      _ -> nil
    end
  end

  defp questions(nil), do: []

  defp questions(text) do
    for line <- String.split(text, "\n"),
        label = String.trim(line),
        label != "" do
      required = String.ends_with?(label, "*")
      label = label |> String.trim_trailing("*") |> String.trim()
      %{"key" => key(label), "label" => label, "required" => required}
    end
  end

  defp key(label) do
    label |> String.downcase() |> String.replace(~r/[^a-z0-9]+/, "_") |> String.trim("_")
  end

  # The page's own fields, filled from the event when editing.
  defp from_event(nil),
    do: %{
      "pay_venmo" => "true",
      "pay_cash" => "true",
      "waitlist_enabled" => "true",
      "timezone" => "America/Los_Angeles",
      "max_per_order" => "4",
      "theme" => "marian",
      "ticket_label" => "Ticket"
    }

  defp from_event(event) do
    Map.merge(
      Map.new(@plain, fn key -> {key, value(Map.get(event, String.to_existing_atom(key)))} end),
      %{
        "starts_at" => datetime_local(event.starts_at),
        "ends_at" => datetime_local(event.ends_at),
        "price" =>
          event.price_cents && :erlang.float_to_binary(event.price_cents / 100, decimals: 2),
        "pay_venmo" => to_string(:venmo in event.payment_methods),
        "pay_cash" => to_string(:cash in event.payment_methods),
        "waitlist_enabled" => to_string(event.waitlist_enabled),
        "questions" =>
          Enum.map_join(event.questions, "\n", fn q ->
            q["label"] <> if(q["required"], do: " *", else: "")
          end)
      }
    )
  end

  defp value(nil), do: nil
  defp value(v), do: to_string(v)

  defp datetime_local(nil), do: nil
  defp datetime_local(at), do: at |> NaiveDateTime.to_iso8601() |> String.slice(0, 16)

  defp error(form, field) do
    for {^field, message} <- AshPhoenix.Form.errors(form.source), do: message
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class="su-page" style="max-width:640px">
      <div class="su-body">
        <.link
          navigate={if @event, do: ~p"/organize/#{@event.slug}", else: ~p"/organize"}
          class="su-back"
        >&lsaquo; Back</.link>
        <h1 class="su-mt12">{if @event, do: "Edit event", else: "New event"}</h1>

        <.form for={@form} id="event-form" phx-change="validate" phx-submit="save" class="su-mt16">
          <div class="su-stack">
            <h2 class="su-mt8">The event</h2>
            <.text name="title" label="Title" params={@params} errors={error(@form, :title)} required />
            <div class="su-row">
              <.text
                name="slug"
                label="Link"
                hint="lumenviae.org/e/..."
                params={@params}
                errors={error(@form, :slug)}
                required
              />
              <.text
                name="code_prefix"
                label="Code prefix"
                hint="UNV"
                params={@params}
                errors={error(@form, :code_prefix)}
                required
              />
            </div>
            <.text
              name="kicker"
              label="Small line above the title"
              hint="Sacred Heart Church, Fresno"
              params={@params}
              errors={[]}
            />
            <div class="su-row">
              <.text name="wordmark" label="Banner word" hint="UNVEILED" params={@params} errors={[]} />
              <.text name="tagline" label="Tagline" hint="for the flyer" params={@params} errors={[]} />
            </div>
            <.text
              name="description"
              label="What happens"
              type="textarea"
              params={@params}
              errors={[]}
            />

            <h2 class="su-mt16">When and where</h2>
            <div class="su-row">
              <.text
                name="starts_at"
                label="Starts"
                type="datetime-local"
                params={@params}
                errors={error(@form, :starts_at)}
                required
              />
              <.text
                name="ends_at"
                label="Ends"
                type="datetime-local"
                params={@params}
                errors={error(@form, :ends_at)}
              />
            </div>
            <div class="su-row">
              <.text
                name="checkin_note"
                label="Check-in note"
                hint="check-in 8:30"
                params={@params}
                errors={[]}
              />
              <.text
                name="timezone"
                label="Time zone"
                params={@params}
                errors={error(@form, :timezone)}
                required
              />
            </div>
            <.text
              name="venue"
              label="Venue"
              hint="St. Patrick Hall, Sacred Heart Church"
              params={@params}
              errors={[]}
            />
            <.text name="address" label="Address" params={@params} errors={[]} />

            <h2 class="su-mt16">Spots and price</h2>
            <div class="su-row">
              <.text
                name="capacity"
                label="Spots"
                type="number"
                params={@params}
                errors={error(@form, :capacity)}
                required
              />
              <.text
                name="max_per_order"
                label="Most per person"
                type="number"
                params={@params}
                errors={error(@form, :max_per_order)}
                required
              />
            </div>
            <div class="su-row">
              <.text
                name="price"
                label="Price per ticket ($)"
                hint="blank until decided"
                params={@params}
                errors={error(@form, :price_cents)}
                inputmode="decimal"
              />
              <.text
                name="price_note"
                label="Price note"
                hint="lunch included"
                params={@params}
                errors={[]}
              />
            </div>
            <.text
              name="ticket_label"
              label="Ticket name"
              hint="Retreat ticket"
              params={@params}
              errors={error(@form, :ticket_label)}
            />
            <label class="su-check">
              <input type="hidden" name="event[waitlist_enabled]" value="false" />
              <input
                type="checkbox"
                name="event[waitlist_enabled]"
                value="true"
                checked={@params["waitlist_enabled"] == "true"}
              /> Keep a waitlist once full
            </label>

            <h2 class="su-mt16">Payment</h2>
            <div class="su-row">
              <label class="su-check">
                <input type="hidden" name="event[pay_venmo]" value="false" />
                <input
                  type="checkbox"
                  name="event[pay_venmo]"
                  value="true"
                  checked={@params["pay_venmo"] == "true"}
                /> Venmo
              </label>
              <label class="su-check">
                <input type="hidden" name="event[pay_cash]" value="false" />
                <input
                  type="checkbox"
                  name="event[pay_cash]"
                  value="true"
                  checked={@params["pay_cash"] == "true"}
                /> Cash
              </label>
            </div>
            <div class="su-row">
              <.text
                name="venmo_handle"
                label="Venmo handle"
                hint="without the @"
                params={@params}
                errors={error(@form, :venmo_handle)}
              />
              <.text name="venmo_name" label="Name Venmo shows" params={@params} errors={[]} />
            </div>
            <.text
              name="cash_instructions"
              label="Where to pay cash"
              hint="After Sunday Mass, or at check-in"
              params={@params}
              errors={[]}
            />

            <h2 class="su-mt16">Questions and contact</h2>
            <.text
              name="questions"
              label="Extra questions"
              hint="one per line; end with * if required"
              type="textarea"
              params={@params}
              errors={error(@form, :questions)}
            />
            <div class="su-row">
              <.text name="contact_name" label="Who to text" params={@params} errors={[]} />
              <.text name="contact_phone" label="Their phone" params={@params} errors={[]} />
            </div>
            <.text
              name="mailing_list_label"
              label="Mailing list box"
              hint="Email me about future retreats"
              params={@params}
              errors={[]}
            />

            <h2 class="su-mt16">Flyer and look</h2>
            <.text name="hosted_by" label="Hosted by" params={@params} errors={[]} />
            <.text name="flyer_quote" label="Quote" type="textarea" params={@params} errors={[]} />
            <div class="su-row">
              <.text
                name="flyer_quote_ref"
                label="Quote source"
                hint="2 Corinthians 3:18"
                params={@params}
                errors={[]}
              />
              <label class="su-field">
                <span>Colors</span>
                <select name="event[theme]">
                  <option
                    :for={theme <- ~w(marian vellum blue green)}
                    value={theme}
                    selected={@params["theme"] == theme}
                  >
                    {String.capitalize(theme)}
                  </option>
                </select>
              </label>
            </div>
          </div>
          <button type="submit" class="su-btn su-mt24" phx-disable-with="Saving...">Save</button>
        </.form>
      </div>
    </main>
    """
  end

  attr :name, :string, required: true
  attr :label, :string, required: true
  attr :params, :map, required: true
  attr :errors, :list, required: true
  attr :type, :string, default: "text"
  attr :hint, :string, default: nil
  attr :rest, :global, include: ~w(required inputmode)

  defp text(assigns) do
    ~H"""
    <label class="su-field">
      <span>{@label} <span :if={@hint} class="su-hint">{@hint}</span></span>
      <textarea :if={@type == "textarea"} name={"event[#{@name}]"} {@rest}>{@params[@name]}</textarea>
      <input
        :if={@type != "textarea"}
        type={@type}
        name={"event[#{@name}]"}
        value={@params[@name]}
        {@rest}
      />
      <span :for={message <- @errors} class="su-error">{message}</span>
    </label>
    """
  end
end
