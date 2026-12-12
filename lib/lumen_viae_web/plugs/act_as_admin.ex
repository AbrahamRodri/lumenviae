defmodule LumenViaeWeb.Plugs.ActAsAdmin do
  @moduledoc """
  Makes the signed-in admin, if there is one, the request's Ash actor.

  The console's pages pass the actor themselves and need no plug. The page
  where an admin approves an MCP connection is AshAuthentication's, and it
  asks the connection who is there; with nobody, it sends the visitor to
  sign in and back.
  """
  def init(opts), do: opts

  def call(conn, _opts), do: Ash.PlugHelpers.set_actor(conn, conn.assigns[:current_admin])
end
