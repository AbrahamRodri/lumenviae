defmodule SignupWeb.Organizer.EventsLive do
  @moduledoc "Every event, newest first, with its status and spots; and New event."
  use SignupWeb, :live_view

  alias SignupWeb.Format
  alias SignupWeb.Organizer.Shared

  @impl true
  def mount(_params, _session, socket) do
    actor = SignupWeb.Host.actor(socket)

    events =
      [actor: actor, load: [:spots_taken, :waitlist_spots]]
      |> Signup.list_events!()
      |> Enum.sort_by(& &1.starts_at, {:desc, NaiveDateTime})

    {:ok,
     socket |> assign(:noindex, true) |> assign(:page_title, "Events") |> assign(:events, events)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class="su-wide">
      <.flash_group flash={@flash} />
      <div class="su-head">
        <h1>Events</h1>
        <.link navigate={~p"/organize/new"} class="su-btn su-btn-sm">New event</.link>
      </div>
      <div class="su-card su-mt16">
        <table :if={@events != []} class="su-table">
          <thead>
            <tr>
              <th scope="col">Event</th>
              <th scope="col">Date</th>
              <th scope="col">Status</th>
              <th scope="col" class="right">Spots</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={event <- @events}>
              <th scope="row"><.link navigate={~p"/organize/#{event.slug}"}>{event.title}</.link></th>
              <td>{Format.short_date(event.starts_at)}</td>
              <td>{Shared.status_name(event.status)}</td>
              <td class="right num">
                {event.spots_taken} of {event.capacity}<span
                  :if={event.waitlist_spots > 0}
                  class="muted"
                > + {event.waitlist_spots} waiting</span>
              </td>
            </tr>
          </tbody>
        </table>
        <p :if={@events == []} class="su-empty">No events yet.</p>
      </div>
    </main>
    """
  end
end
