defmodule SignupWeb.Organizer.FlyerController do
  @moduledoc """
  The printable flyer (design screen 10): US Letter, the event's details and
  a QR code to its page with `?src=flyer`, so registrations from paper are
  counted. The featured event's QR uses the short `/retreat` link. Print it
  to PDF from the browser; the print bar hides itself on paper.
  """
  use SignupWeb, :controller

  alias SignupWeb.Organizer.Shared

  def show(conn, %{"slug" => slug}) do
    event = Shared.event!(slug, SignupWeb.Host.actor(conn))

    link =
      if Application.get_env(:lumen_viae, Signup, [])[:featured_slug] == event.slug,
        do: url(~p"/retreat"),
        else: url(~p"/e/#{event.slug}")

    conn
    |> put_root_layout(html: {SignupWeb.Layouts, :root})
    |> put_layout(false)
    |> put_view(SignupWeb.Organizer.FlyerHTML)
    |> render(:show,
      event: event,
      qr_url: link <> "?src=flyer",
      short_url: short(link),
      page_title: "Flyer: " <> event.title,
      theme: event.theme,
      noindex: true
    )
  end

  # lumenviae.org/retreat, for print: no scheme, no www.
  defp short(full) do
    full |> String.replace(~r{^https?://}, "") |> String.replace(~r{^www\.}, "")
  end
end
