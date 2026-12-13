defmodule LumenViaeWeb.TestTraffic do
  @moduledoc """
  Requests that say they are tests, and so are never counted: our own
  checks, the browser smoke test, a debug build of an app, a browser an
  agent is driving.

  Two ways to say so:

    * the header `x-lumenviae-test: 1`, for a script or an app;
    * the cookie `lv_test=1`, for a browser. Opening any page with
      `?lv_test=1` sets it for a year, and `?lv_test=0` takes it away; both
      then open the page at its plain address.

  A test is answered exactly as a visitor is, the same pages and the same
  `201`, and leaves nothing in the figures: no page view, no completion, no
  devotion, and no analytics tag in the page. Anybody may say it; all it
  does is leave them out.

  As a plug, in the `:browser` pipeline after `:fetch_session`, it keeps the
  cookie and puts the answer in the session, because a LiveView's socket
  does not bring the header. See "Keeping tests and crawlers out" in
  docs/COMPLETION_ANALYTICS.md.
  """
  @behaviour Plug

  import Plug.Conn

  alias LumenViaeWeb.BotDetection

  @header "x-lumenviae-test"
  @name "lv_test"
  @cookie [max_age: 365 * 24 * 60 * 60, same_site: "Lax"]

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    conn = fetch_query_params(conn)

    case conn.query_params do
      %{@name => "1"} -> conn |> put_resp_cookie(@name, "1", @cookie) |> without_marker()
      %{@name => "0"} -> conn |> delete_resp_cookie(@name, @cookie) |> without_marker()
      _other -> put_answer(conn)
    end
  end

  defp put_answer(conn) do
    if test?(conn),
      do: put_session(conn, :test_traffic, true),
      else: delete_session(conn, :test_traffic)
  end

  # The same page without the marker in its address: copied and shared, it
  # would mark everybody who opened it.
  defp without_marker(conn) do
    path = "/" <> Enum.join(conn.path_info, "/")

    to =
      case Map.delete(conn.query_params, @name) do
        none when none == %{} -> path
        params -> path <> "?" <> Plug.Conn.Query.encode(params)
      end

    conn |> Phoenix.Controller.redirect(to: to) |> halt()
  end

  @doc "Whether a request says it is a test."
  def test?(%Plug.Conn{} = conn) do
    get_req_header(conn, @header) == ["1"] or fetch_cookies(conn).cookies[@name] == "1"
  end

  @doc "Whether the page a LiveView belongs to was opened by a test."
  def from_session(%{"test_traffic" => true}), do: true
  def from_session(_session), do: false

  @doc "Whether a request is left out of the figures: a test, or an automated client."
  def uncounted?(%Plug.Conn{} = conn),
    do: test?(conn) or BotDetection.bot?(BotDetection.user_agent(conn))
end
