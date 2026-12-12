defmodule LumenViaeWeb.PageViewsTest do
  @moduledoc """
  What the website counts as a page view: one for each page opened, by a
  full load or by a link inside the site, and none for a crawler, the
  console, a reconnect or a page fetched ahead.

  Not async: the counts are held by one process for the whole node, which
  each test empties before it starts.
  """
  use LumenViaeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias LumenViae.Rosary
  alias LumenViae.Rosary.PageViewTally
  alias LumenViaeWeb.PageViews

  @browser "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Version/17.2 Safari/605.1.15"

  setup do
    # What other tests left behind, written into this test's sandbox and
    # cleared from it.
    Rosary.flush_page_views()
    LumenViae.Repo.delete_all(PageViewTally)

    {:ok, conn: put_req_header(build_conn(), "user-agent", @browser)}
  end

  defp views do
    Rosary.flush_page_views()
    PageViewTally |> Ash.read!(actor: admin()) |> Map.new(&{&1.path, &1.count})
  end

  test "a page load is counted under its route, never the address asked for", %{conn: conn} do
    get(conn, "/")
    get(conn, "/mysteries/joyful")
    get(conn, "/mysteries/glorious")
    get(conn, "/mysteries/glorious/pray?form=holy")

    assert views() == %{"/" => 1, "/mysteries/:category" => 2, "/mysteries/:category/pray" => 1}
  end

  test "opening a page's socket does not count it again", %{conn: conn} do
    {:ok, _view, _html} = live(conn, "/mysteries/joyful")
    assert views() == %{"/mysteries/:category" => 1}
  end

  test "moving within a page is not a view", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/mysteries/joyful/pray?form=holy")
    render_keydown(view, "key_nav", %{"key" => " "})
    assert views() == %{"/mysteries/:category/pray" => 1}
  end

  describe "a link inside the site" do
    defp join(conn, path, connect_params) do
      conn |> put_connect_params(connect_params) |> live(path)
    end

    test "is counted once, at the page's first mount", %{conn: conn} do
      referer = "http://www.example.com/"
      # The test client always loads the page first, so one view is the
      # load's and the second is the link's.
      {:ok, _view, _html} =
        join(conn, "/mysteries/joyful", %{"_live_referer" => referer, "_mounts" => 0})

      assert views() == %{"/mysteries/:category" => 2}
    end

    # The test client always says `_mounts` is zero, so the hook is asked
    # directly: a socket it means to count gets a hook, any other none.
    test "is not counted again when the socket reconnects" do
      socket = fn connect_params ->
        %Phoenix.LiveView.Socket{
          transport_pid: self(),
          router: LumenViaeWeb.Router,
          private: %{
            connect_params: connect_params,
            connect_info: %{user_agent: @browser},
            lifecycle: %Phoenix.LiveView.Lifecycle{}
          }
        }
      end

      link = socket.(%{"_live_referer" => "http://www.example.com/", "_mounts" => 0})
      assert {:cont, hooked} = PageViews.on_mount(:default, %{}, %{}, link)
      assert hooked != link

      for params <- [
            %{"_live_referer" => "http://www.example.com/", "_mounts" => 1},
            %{"_mounts" => 0},
            %{"_mounts" => 2}
          ] do
        other = socket.(params)
        assert PageViews.on_mount(:default, %{}, %{}, other) == {:cont, other}, inspect(params)
      end
    end

    test "is not counted for a crawler", %{conn: conn} do
      {:ok, _view, _html} =
        conn
        |> put_req_header("user-agent", "Mozilla/5.0 (compatible; Googlebot/2.1)")
        |> join("/mysteries/joyful", %{"_live_referer" => "http://x.example/", "_mounts" => 0})

      assert views() == %{}
    end
  end

  test "the referring site and the campaign are kept, the rest of both is not", %{conn: conn} do
    conn
    |> put_req_header("referer", "https://www.reddit.com/r/Catholicism?user=42")
    |> get("/?utm_source=Reddit&utm_medium=social&utm_campaign=advent&fbclid=abc123")

    Rosary.flush_page_views()

    assert [tally] = Ash.read!(PageViewTally, actor: admin())

    assert %{
             path: "/",
             referrer_host: "reddit.com",
             utm_source: "reddit",
             utm_medium: "social",
             utm_campaign: "advent",
             count: 1
           } = tally
  end

  test "nothing about the visitor has anywhere to go" do
    columns = PageViewTally |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)

    assert Enum.sort(columns) ==
             ~w(count day id path referrer_host utm_campaign utm_medium utm_source)a
  end

  test "a view sets no cookie of its own", %{conn: conn} do
    cookies = conn |> get("/mysteries") |> Map.fetch!(:resp_cookies) |> Map.keys()
    assert cookies -- ["_lumen_viae_key"] == []
  end

  test "what is not somebody opening a page is not counted", %{conn: conn} do
    head(conn, "/")
    conn |> put_req_header("sec-purpose", "prefetch;prerender") |> get("/")
    conn |> put_req_header("purpose", "prefetch") |> get("/")
    conn |> put_req_header("user-agent", "Googlebot/2.1") |> get("/")
    # A redirect, an API answer, the console and its sign-in.
    get(conn, "/dashboard")
    get(conn, "/api/mysteries")
    get(conn, "/admin/login")
    conn |> log_in_admin() |> get("/admin")
    assert_error_sent 404, fn -> get(conn, "/mysteries/cheerful") end

    assert views() == %{}
  end

  test "an address over its hourly limit is served and not counted", %{conn: conn} do
    LumenViae.Test.HourWindow.clear_of_the_edge()
    LumenViae.Test.EnvStub.put_env(:lumen_viae, :page_views_per_hour, 2)
    conn = put_req_header(conn, "fly-client-ip", LumenViae.Test.Addresses.unique_ip())

    for _ <- 1..4, do: assert(conn |> get("/mysteries") |> html_response(200))

    assert views() == %{"/mysteries" => 2}
  end
end
