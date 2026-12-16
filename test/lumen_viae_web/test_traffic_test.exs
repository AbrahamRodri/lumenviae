defmodule LumenViaeWeb.TestTrafficTest do
  @moduledoc """
  A request that says it is a test, by header or by cookie, is answered as a
  visitor is and leaves nothing in the figures, on every way in: a page
  load, a link inside the site, Complete on the website, and the three APIs.

  Not async: page views are held by one process for the whole node.
  """
  use LumenViaeWeb.ConnCase, async: false
  use Oban.Testing, repo: LumenViae.Repo

  import LumenViae.Test.EnvStub, only: [put_env: 1]
  import LumenViaeWeb.JsonApiHelpers
  import Phoenix.LiveViewTest

  alias LumenViae.Repo
  alias LumenViae.Rosary
  alias LumenViae.Rosary.DevotionTally
  alias LumenViae.Rosary.PageViewTally
  alias LumenViae.Test.Addresses
  alias LumenViaeWeb.TestTraffic

  @browser "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Version/17.2 Safari/605.1.15"
  @ios "app/7 CFNetwork/3826.500.111 Darwin/25.0.0"

  setup do
    Rosary.flush_page_views()
    Repo.delete_all(PageViewTally)

    {:ok, set} =
      Rosary.create_meditation_set(%{name: "Tested", category: "joyful"}, actor: admin())

    LumenViae.Test.Sets.with_meditation(set)

    conn =
      build_conn()
      |> put_req_header("user-agent", @browser)
      |> put_req_header("fly-client-ip", Addresses.unique_ip())

    {:ok, conn: conn, set: set}
  end

  defp tested(conn), do: put_req_header(conn, "x-lumenviae-test", "1")
  defp from_app(conn), do: put_req_header(conn, "user-agent", @ios)

  defp views do
    Rosary.flush_page_views()
    PageViewTally |> Ash.read!(actor: admin()) |> Enum.map(& &1.count) |> Enum.sum()
  end

  defp completions, do: Rosary.count_total_completions(actor: admin())

  describe "a page view" do
    test "is not counted with the header or the cookie, and is without them", %{conn: conn} do
      assert conn |> tested() |> get("/") |> html_response(200)
      assert conn |> put_req_cookie("lv_test", "1") |> get("/") |> html_response(200)
      assert views() == 0

      # Only the value 1 says so.
      conn |> put_req_header("x-lumenviae-test", "0") |> get("/")
      assert views() == 1
    end

    test "?lv_test=1 marks the browser and ?lv_test=0 unmarks it, each leaving the address",
         %{conn: conn} do
      marked = get(conn, "/prayers?lv_test=1&q=ave+maria")
      assert redirected_to(marked) == "/prayers?q=ave+maria"
      assert %{value: "1", max_age: age} = marked.resp_cookies["lv_test"]
      assert age > 300 * 24 * 60 * 60

      marked = marked |> recycle() |> put_req_header("user-agent", @browser) |> get("/mysteries")
      assert html_response(marked, 200)
      assert views() == 0

      unmarked = marked |> recycle() |> get("/mysteries?lv_test=0")
      assert redirected_to(unmarked) == "/mysteries"
      unmarked |> recycle() |> put_req_header("user-agent", @browser) |> get("/mysteries")
      assert views() == 1
    end

    test "through a link inside the site is not counted either", %{conn: conn} do
      connect = %{"_live_referer" => "http://www.example.com/", "_mounts" => 0}
      {:ok, _view, _html} = conn |> tested() |> put_connect_params(connect) |> live("/mysteries")
      assert views() == 0
    end
  end

  test "Complete on the website says so and records nothing", %{conn: conn, set: set} do
    {:ok, view, _html} =
      conn |> tested() |> live("/meditation-sets/#{set.id}/pray?mystery=closing&step=999")

    assert view |> element("#prayer-next") |> render_click() =~ ~r/you have prayed/i
    assert completions() == 0
  end

  describe "a completion from an app" do
    test "answers the 201 it always does on v1, and is not kept", %{conn: conn, set: set} do
      body =
        conn
        |> from_app()
        |> tested()
        |> post("/api/completions", %{meditation_set_id: set.id})
        |> json_response(201)

      set_id = set.id

      assert %{"id" => id, "meditation_set_id" => ^set_id, "completed_at" => at} = body["data"]
      assert is_integer(id) and is_binary(at)
      assert completions() == 0
    end

    test "answers 201 on /api/v2, is not kept, and asks for no place", %{conn: conn, set: set} do
      put_env([{:lumen_viae, :geolocation, enabled: true, provider: :ipapi_co}])

      record = fn conn ->
        conn
        |> from_app()
        |> put_req_header("fly-client-ip", "203.0.77.21")
        |> post_v2("/completions", %{
          data: %{type: "completion", attributes: %{meditation_set_id: set.id}}
        })
        |> v2_response(201)
      end

      record.(tested(conn))
      assert completions() == 0
      assert all_enqueued(queue: :geolocation) == []

      # The same request from a real client does both.
      record.(conn)
      assert completions() == 1
      assert [_lookup] = all_enqueued(queue: :geolocation)
    end

    test "answers on GraphQL with its fields, and is not kept", %{conn: conn, set: set} do
      query = """
      mutation { recordCompletion(input: {meditationSetId: "#{set.id}"}) {
        result { id meditationSetId completedAt } errors { code } } }
      """

      body =
        conn
        |> from_app()
        |> tested()
        |> post("/api/graphql", %{query: query})
        |> json_response(200)

      assert %{"result" => %{"id" => _, "completedAt" => _}, "errors" => []} =
               body["data"]["recordCompletion"]

      assert completions() == 0
    end

    test "is refused for what a real one is refused for", %{conn: conn} do
      conn = conn |> from_app() |> tested()
      assert conn |> post("/api/completions", %{meditation_set_id: 0}) |> json_response(422)

      # A test that forgot to name itself learns it here, not in production.
      assert conn
             |> put_req_header("user-agent", "okhttp/4.12.0")
             |> post("/api/completions", %{meditation_set_id: 1})
             |> json_response(403)
    end
  end

  test "a devotion answers 201 and adds nothing to a count", %{conn: conn} do
    send = fn conn ->
      conn
      |> from_app()
      |> post_v2("/events", %{data: %{type: "event", attributes: %{event: "chant_played"}}})
      |> v2_response(201)
    end

    assert send.(tested(conn))["data"]["attributes"] == %{"event" => "chant_played"}
    assert Ash.read!(DevotionTally, actor: admin()) == []

    send.(conn)
    send.(tested(conn))
    assert [%{count: 1}] = Ash.read!(DevotionTally, actor: admin())
  end

  test "a request is left out when it is a test or automated, and only then", %{conn: conn} do
    refute TestTraffic.uncounted?(conn)
    assert TestTraffic.uncounted?(tested(conn))
    assert conn |> put_req_header("user-agent", "curl/8.4.0") |> TestTraffic.uncounted?()
  end
end
