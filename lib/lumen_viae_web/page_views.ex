defmodule LumenViaeWeb.PageViews do
  @moduledoc """
  Counts the public website's page views, first-party: no cookie, no script
  and nothing about the visitor. What is kept is
  `LumenViae.Rosary.PageViewTally`'s to say; this module decides what is a
  view and reads the page's route, referrer and campaign tags.

  A page is opened in one of two ways, and each is counted once:

    * **A full page load** goes through the `:browser` pipeline, where this
      module is a plug. It counts a `GET` answered `200` with HTML.
    * **Following a link inside the site** does not: LiveView mounts the
      next page over the socket that is already open. The public live
      session runs `on_mount/4`, which counts a page reached that way. A
      full load connects a socket too, and so does every reconnect, so it
      counts only a socket the browser says it opened by navigating
      (`_live_referer`), and only its first mount (`_mounts` of zero).
      Moving within a page (a patch: the next bead of a Rosary) is not a
      view. A navigation whose answer is lost on the way is tried again by the
      browser, and counts twice; that is rare and accepted.

  Not counted: the console, a crawler (`LumenViae.BotDetection`), a visit
  that says it is a test (`LumenViaeWeb.TestTraffic`), a `HEAD`
  (`note_head/2`, since `Plug.Head` makes one look like a `GET`), and a
  page a browser fetched ahead in case it was wanted.
  """

  import Phoenix.LiveView,
    only: [
      attach_hook: 4,
      connected?: 1,
      detach_hook: 3,
      get_connect_info: 2,
      get_connect_params: 1
    ]

  import Plug.Conn

  require Logger

  alias LumenViae.BotDetection
  alias LumenViae.Rosary
  alias LumenViaeWeb.ClientIP
  alias LumenViaeWeb.Endpoint
  alias LumenViaeWeb.Router
  alias LumenViaeWeb.TestTraffic

  @doc """
  Marks a `HEAD` request before `Plug.Head` turns it into a `GET`. A plug for
  the endpoint.
  """
  def note_head(%Plug.Conn{method: "HEAD"} = conn, _opts), do: put_private(conn, :head?, true)
  def note_head(conn, _opts), do: conn

  def init(opts), do: opts

  def call(%Plug.Conn{method: "GET"} = conn, _opts) do
    register_before_send(conn, fn conn ->
      if page?(conn), do: count_load(conn)
      conn
    end)
  end

  def call(conn, _opts), do: conn

  defp page?(conn) do
    conn.status == 200 and not Map.get(conn.private, :head?, false) and html?(conn) and
      not prefetch?(conn)
  end

  defp html?(conn) do
    conn |> get_resp_header("content-type") |> Enum.any?(&String.starts_with?(&1, "text/html"))
  end

  defp prefetch?(conn) do
    Enum.any?(~w(sec-purpose purpose x-moz), fn header ->
      conn |> get_req_header(header) |> Enum.any?(&String.contains?(&1, "prefetch"))
    end)
  end

  defp count_load(conn) do
    count(%{
      path: conn.request_path,
      host: conn.host,
      params: conn.query_params,
      referrer: conn |> get_req_header("referer") |> List.first(),
      user_agent: conn |> get_req_header("user-agent") |> List.first(),
      test?: TestTraffic.test?(conn),
      ip: ClientIP.from_conn(conn)
    })
  end

  @doc """
  The public live session's hook: counts a page reached by a link inside the
  site. See the moduledoc for which mounts those are.
  """
  def on_mount(:default, _params, session, socket) do
    if connected?(socket) and navigated?(get_connect_params(socket)) do
      visitor = %{
        referrer: nil,
        user_agent: get_connect_info(socket, :user_agent),
        test?: TestTraffic.from_session(session),
        ip: ClientIP.from_session(session)
      }

      # The page's address is known at the first handle_params, not here.
      {:cont,
       attach_hook(socket, :count_page_view, :handle_params, fn params, uri, socket ->
         %URI{path: path, host: host} = URI.parse(uri)
         count(Map.merge(visitor, %{path: path || "/", host: host, params: params}))
         {:cont, detach_hook(socket, :count_page_view, :handle_params)}
       end)}
    else
      {:cont, socket}
    end
  end

  defp navigated?(%{"_live_referer" => referer, "_mounts" => 0}) when is_binary(referer),
    do: true

  defp navigated?(_params), do: false

  # The page matters more than its count: this runs while the answer is being
  # sent, where an error would turn a good page into a 500.
  defp count(view) do
    count!(view)
  rescue
    exception ->
      Logger.warning("Page view not counted: #{Exception.message(exception)}")
      :ok
  end

  defp count!(view) do
    with false <- view.test? or BotDetection.bot?(view.user_agent),
         path when is_binary(path) <- template(view) do
      Rosary.count_page_view(path, %{
        referrer: view.referrer,
        params: view.params,
        own_hosts: [view.host, Endpoint.host()],
        ip: view.ip
      })
    end

    :ok
  end

  # The route's own pattern (`/meditation-sets/:id/pray`), or nil for the
  # console's pages and an address no route answers.
  defp template(%{path: path, host: host}) do
    case Phoenix.Router.route_info(Router, "GET", path, host) do
      %{route: "/admin" <> _} -> nil
      %{route: "/dev" <> _} -> nil
      %{route: route} -> route
      :error -> nil
    end
  end
end
