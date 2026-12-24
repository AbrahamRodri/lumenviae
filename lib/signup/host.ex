defmodule Signup.Host do
  @moduledoc """
  The one place the domain names the app it runs inside.

  Today that app is Lumen Viae, so the Repo is `LumenViae.Repo`. In an app of
  its own this module points at that app's Repo and nothing else changes.
  The web side's seams (login and router) are `SignupWeb.Host` and
  `SignupWeb.Router`.
  """

  @doc "The Ecto repo every Signup resource is stored through."
  def repo, do: LumenViae.Repo

  @doc """
  Whether an actor may act as an organizer.

  Organizers sign in with the host app's own login (a Lumen Viae admin), so
  any actor the host hands over is one. A separate organizer role would be
  decided here.
  """
  def organizer?(actor), do: not is_nil(actor)
end
