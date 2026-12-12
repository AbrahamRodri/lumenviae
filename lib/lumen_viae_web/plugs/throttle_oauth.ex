defmodule LumenViaeWeb.Plugs.ThrottleOauth do
  @moduledoc """
  Caps what one address may ask of the OAuth endpoints Claude calls to
  connect to the MCP server, in any 15 minutes: 10 registrations
  (`:oauth_registrations_per_ip`), each of which writes a row, and 100
  requests for tokens (`:oauth_requests_per_ip`). Reading the metadata is
  free.

  The protocol leaves these open, since a client calls them before anybody
  has signed in. A connected client asks for a token about once an hour.
  Signing in is throttled where the password is checked
  (`LumenViaeWeb.Plugs.ThrottleSignIn`). Addresses and counters are as
  `LumenViae.Limits` describes.
  """
  import Plug.Conn

  alias LumenViae.Limits
  alias LumenViae.Limits.Backend
  alias LumenViaeWeb.ClientIP

  @window_ms :timer.minutes(15)
  @registrations 10
  @requests 100

  def init(opts), do: opts

  def call(%Plug.Conn{method: "POST"} = conn, _opts) do
    {name, limit} = budget(conn.path_info)

    case Backend.hit("oauth_#{name}:" <> address(conn), @window_ms, limit) do
      {:allow, _count} -> conn
      {:deny, _wait} -> refuse(conn)
    end
  end

  def call(conn, _opts), do: conn

  defp budget(path_info) do
    if List.last(path_info) == "register",
      do: {"register", limit(:oauth_registrations_per_ip, @registrations)},
      else: {"token", limit(:oauth_requests_per_ip, @requests)}
  end

  defp limit(setting, default), do: Application.get_env(:lumen_viae, setting, default)

  defp address(conn), do: conn |> ClientIP.from_conn() |> Kernel.||("unknown") |> Limits.address()

  defp refuse(conn) do
    conn
    |> put_resp_content_type("application/json")
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("retry-after", @window_ms |> Limits.retry_after() |> to_string())
    |> send_resp(429, ~s({"error":"temporarily_unavailable"}))
    |> halt()
  end
end
