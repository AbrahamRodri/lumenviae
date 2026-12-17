defmodule LumenViaeWeb.Components.SiteTagsTest do
  @moduledoc """
  The analytics tags: Cloudflare's token on every public page and nowhere
  else, Google's and Clarity's scripts never written by the server, nothing
  for a crawler or a test, and nothing at all unless configured. What the browser does after Accept is checked by
  scripts/e2e.
  """
  # Not async: the ids are application config
  use LumenViaeWeb.ConnCase, async: false

  alias LumenViaeWeb.Components.SiteTags

  import Phoenix.LiveViewTest, only: [render_component: 2]

  @hosts ~w(cloudflare-beacon cloudflareinsights googletagmanager google-analytics clarity.ms)

  defp configure(ids) do
    Application.put_env(:lumen_viae, :site_tags, ids)
    on_exit(fn -> Application.delete_env(:lumen_viae, :site_tags) end)
  end

  defp all_on(_context) do
    configure(cloudflare_token: "cf-token", ga_id: "G-TEST", clarity_id: "clarity-test")
  end

  defp assert_untagged(conn, path) do
    body = conn |> get(path) |> html_response(200)

    for host <- @hosts, do: refute(body =~ host, "#{path} names #{host}")
    refute body =~ "site-consent", "#{path} has the banner"
  end

  defp doc(conn, path), do: conn |> get(path) |> html_response(200) |> Floki.parse_document!()

  test "with nothing configured a page carries no tag, banner or footer link", %{conn: conn} do
    html = conn |> get("/") |> html_response(200)

    for host <- @hosts, do: refute(html =~ host)
    refute html =~ "site-consent"
    refute html =~ "Cookie settings"
  end

  describe "with all three configured" do
    setup :all_on

    test "a public page carries Cloudflare's token for the browser to load", %{conn: conn} do
      for path <- ["/", "/mysteries/joyful", "/privacy-policy"] do
        assert conn
               |> doc(path)
               |> Floki.attribute("head meta[name=cloudflare-beacon]", "content") ==
                 ["cf-token"]
      end
    end

    test "a crawler, an automated browser and a test get none of it", %{conn: conn} do
      for agent <- [
            "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)",
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 HeadlessChrome/143.0 Safari/537.36",
            "curl/8.4.0"
          ] do
        conn |> put_req_header("user-agent", agent) |> assert_untagged("/")
      end

      conn |> put_req_header("x-lumenviae-test", "1") |> assert_untagged("/")
      conn |> put_req_cookie("lv_test", "1") |> assert_untagged("/mysteries")
    end

    test "a server opened at this machine's own address gets none of it", %{conn: conn} do
      for host <- ~w(localhost 127.0.0.1), do: assert_untagged(%{conn | host: host}, "/")
    end

    # The sender's intention is in this page's address, after the #, and each
    # of these scripts reads the address. Nor may a script be left running
    # from the page before: that takes a LiveView or the site's own script,
    # so a page with neither is always a full load.
    test "an invitation to pray carries none of it, whatever was accepted", %{conn: conn} do
      conn = put_req_cookie(conn, "_ga", "GA1.1.1.1")

      for path <- ~w(/pray-together /pray-together/joyful /pray-together/joyful/aloud
                     /pray-together/cheerful/zzz) do
        assert_untagged(conn, path)

        html = conn |> get(path) |> html_response(200)
        assert [script] = html |> Floki.parse_document!() |> Floki.find("script")
        assert Floki.attribute(script, "src") == []
        refute html =~ "data-phx-"
        refute html =~ "gtag"
      end
    end

    test "nor does the not found page of a broken invitation", %{conn: conn} do
      for path <- ["/pray-together/joyful/aloud/more", "/Pray-Together/joyful/aloud"] do
        body = conn |> get(path) |> html_response(404)
        for host <- @hosts, do: refute(body =~ host, "#{path} names #{host}")
        refute body =~ "site-consent"
      end
    end

    test "an invitation's intention, sent by mistake in the query, is not repeated",
         %{conn: conn} do
      html = conn |> get("/pray-together/joyful/aloud?for=For%20Anna") |> html_response(200)
      refute html =~ "Anna"
    end

    # A request carries no answer to the banner (it is kept in the browser's
    # storage), so the server can never know of a yes.
    test "Google's and Clarity's scripts are never in the page", %{conn: conn} do
      html = conn |> get("/") |> html_response(200)

      refute html =~ "googletagmanager"
      refute html =~ "google-analytics"
      refute html =~ "clarity.ms"
      refute html =~ "gtag("
    end

    test "the banner is drawn hidden, with two equal buttons and the ids", %{conn: conn} do
      doc = doc(conn, "/")
      [banner] = Floki.find(doc, "section#site-consent")

      assert Floki.attribute(banner, "hidden") != []
      assert Floki.attribute(banner, "data-ga-id") == ["G-TEST"]
      assert Floki.attribute(banner, "data-clarity-id") == ["clarity-test"]

      buttons = Floki.find(banner, "button[data-consent]")
      assert Enum.map(buttons, &String.trim(Floki.text(&1))) == ["Accept", "Decline"]
      assert buttons |> Floki.attribute("class") |> Enum.uniq() |> length() == 1

      assert Floki.find(doc, "footer button[data-role=cookie-settings]") != []
      assert Floki.attribute(doc, "body", "data-clarity-mask") == ["true"]
    end

    test "the sign-in page and the Advent pages carry none of it", %{conn: conn} do
      for path <- ["/admin/login", "/advent"], do: assert_untagged(conn, path)
    end

    # /admin/data and /admin/live bring a library's own layout. /admin/jobs
    # does too, but cannot open here: no Oban runs in tests.
    test "the console, signed in, carries none of it", %{conn: conn} do
      conn = LumenViae.Test.Admins.log_in_admin(conn)

      for path <- ["/admin", "/admin/analytics", "/admin/data", "/admin/live/home"] do
        assert_untagged(conn, path)
      end
    end

    test "a console or Advent path draws nothing even in the public layout" do
      for path <- ["/admin", "/admin/data", "/advent", "/advent/x", "/api/voices"] do
        conn = build_conn(:get, path)
        assert String.trim(render_component(&SiteTags.cloudflare/1, conn: conn)) == ""
        assert String.trim(render_component(&SiteTags.consent_banner/1, conn: conn)) == ""
        refute SiteTags.consent_needed?(conn)
      end
    end
  end

  describe "each tag turns off alone" do
    test "Cloudflare only: no banner, for nothing needs asking", %{conn: conn} do
      configure(cloudflare_token: "cf-token", ga_id: nil, clarity_id: nil)
      doc = doc(conn, "/")

      assert Floki.find(doc, "meta[name=cloudflare-beacon]") != []
      assert Floki.find(doc, "#site-consent") == []
      assert Floki.find(doc, "[data-role=cookie-settings]") == []
    end

    test "Clarity off: the banner asks for Google Analytics alone", %{conn: conn} do
      configure(cloudflare_token: nil, ga_id: "G-TEST", clarity_id: nil)
      banner = conn |> doc("/") |> Floki.find("#site-consent")

      assert Floki.attribute(banner, "data-clarity-id") == []
      assert Floki.text(banner) =~ "Google Analytics"
      refute Floki.text(banner) =~ "Clarity"
    end
  end

  test "the report-only policy allows the three script hosts", %{conn: conn} do
    [policy] = conn |> get("/") |> get_resp_header("content-security-policy-report-only")
    [scripts] = Regex.run(~r/script-src [^;]+/, policy)

    for host <-
          ~w(https://static.cloudflareinsights.com https://www.googletagmanager.com https://*.clarity.ms) do
      assert scripts =~ host
    end
  end
end
