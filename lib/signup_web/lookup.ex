defmodule SignupWeb.Lookup do
  @moduledoc """
  Finding the event a page is about. The public finds an open or closed
  event; an organizer signed in finds any, so a draft can be previewed.
  Anything else is a 404.
  """

  def event!(slug, socket, load \\ []) do
    actor = SignupWeb.Host.actor(socket)

    result =
      if actor,
        do: Signup.get_event_by_slug(slug, actor: actor, load: load),
        else: Signup.get_public_event(slug, load: load)

    case result do
      {:ok, event} -> event
      {:error, _} -> raise SignupWeb.NotFound, "no event #{slug}"
    end
  end
end
