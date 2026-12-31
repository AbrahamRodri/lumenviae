defmodule SignupWeb.Organizer.ExportController do
  @moduledoc """
  Every registration for an event as CSV, for a spreadsheet: one row each,
  with the contact, status, payment, the answers to the event's questions,
  and the mailing-list answer. Times are on the event's clock.
  """
  use SignupWeb, :controller

  alias SignupWeb.Organizer.Shared

  def show(conn, %{"slug" => slug}) do
    actor = SignupWeb.Host.actor(conn)
    event = Shared.event!(slug, actor)
    registrations = Signup.list_registrations!(event.id, actor: actor)

    csv = SignupWeb.Organizer.Export.csv(event, registrations)

    conn
    |> put_resp_content_type("text/csv")
    |> put_resp_header(
      "content-disposition",
      ~s(attachment; filename="#{event.slug}-registrations.csv")
    )
    |> send_resp(200, csv)
  end
end
