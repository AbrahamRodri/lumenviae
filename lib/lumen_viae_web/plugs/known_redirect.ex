defmodule LumenViaeWeb.Plugs.KnownRedirect do
  @moduledoc """
  Refuses to show the approval page for an MCP client that asks for the
  admin to be sent anywhere but Claude's own addresses or their own machine.

  A client's addresses are checked when it registers, but the OAuth server
  allows a local one to differ when approval is asked for, and reads it less
  strictly than a browser does (`OauthClient.KnownRedirects`). The answer to
  the page is sealed over the address checked here, so checking the question
  is enough.
  """
  import Plug.Conn

  alias LumenViae.Accounts

  def init(opts), do: opts

  def call(conn, _opts) do
    case fetch_query_params(conn).query_params do
      %{"redirect_uri" => uri} -> if Accounts.known_redirect?(uri), do: conn, else: refuse(conn)
      _none_asked_for -> conn
    end
  end

  defp refuse(conn) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(400, "This link would send your approval to an address that is not Claude's.")
    |> halt()
  end
end
