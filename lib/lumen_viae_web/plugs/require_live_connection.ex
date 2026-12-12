defmodule LumenViaeWeb.Plugs.RequireLiveConnection do
  @moduledoc """
  Refuses an MCP access token whose connection has ended, after
  AshAuthentication's `BearerPlug` has found the token itself genuine.

  A token is good for an hour on its signature alone, so without this a
  client would keep the console for up to an hour after the admin's
  password was replaced. See `LumenViae.Accounts.connection_live?/1`.
  """
  import Plug.Conn

  alias AshAuthentication.Phoenix.Oauth2Server.Errors
  alias LumenViae.Accounts

  def init(opts), do: opts

  def call(%{assigns: %{oauth_claims: claims}} = conn, _opts) do
    if Accounts.connection_live?(claims), do: conn, else: refuse(conn)
  end

  def call(conn, _opts), do: refuse(conn)

  # BearerPlug's own refusal, so a client starts again the same way.
  defp refuse(conn) do
    challenge =
      Errors.bearer_challenge([
        {"resource_metadata", Errors.resource_metadata_url(Accounts.OauthServer, nil, nil)},
        {"error", "invalid_token"},
        {"error_description", "connection ended"}
      ])

    conn
    |> put_resp_header("www-authenticate", challenge)
    |> send_resp(401, "")
    |> halt()
  end
end
