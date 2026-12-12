defmodule LumenViaeWeb.Live.Admin.AnalyticsTest do
  @moduledoc """
  The Analytics screen: Rosaries, devotions and page views over a period.
  """
  use LumenViaeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LumenViae.CentralTime
  alias LumenViae.Rosary
  alias LumenViae.Rosary.DevotionTally
  alias LumenViae.Rosary.PageViewTally

  setup %{conn: conn} do
    {:ok, conn: log_in_admin(conn)}
  end

  defp devotion(event, count, days_ago) do
    Ash.Seed.seed!(DevotionTally, %{
      day: Date.add(CentralTime.today(), -days_ago),
      event: event,
      surface: "ios",
      count: count
    })
  end

  defp views(attrs, count, days_ago \\ 0) do
    Ash.Seed.seed!(
      PageViewTally,
      Map.merge(%{day: Date.add(CentralTime.today(), -days_ago), count: count}, attrs)
    )
  end

  test "shows each kind of count over the chosen period", %{conn: conn} do
    {:ok, _} = Rosary.record_completion(nil, %{form: "scriptural", source: "web"})
    {:ok, _} = Rosary.record_completion(nil, %{form: "guided", source: "ios"})
    devotion("chant_played", 41, 0)
    devotion("novena_day_prayed", 73, 10)
    views(%{path: "/mysteries/:category"}, 52)
    views(%{path: "/", referrer_host: "reddit.com"}, 37)
    views(%{path: "/", utm_source: "parish", utm_medium: "email", utm_campaign: "advent"}, 19, 3)

    {:ok, view, _html} = live(conn, "/admin/analytics")
    html = render(view)

    for text <- [
          "Scriptural Rosary",
          "Guided Rosary",
          "Scriptural Rosary 1",
          "Chants played",
          "41",
          "Novena days",
          "73",
          "/mysteries/:category",
          "52",
          "reddit.com",
          "37",
          "advent",
          "parish / email"
        ] do
      assert html =~ text, "missing #{inspect(text)}"
    end

    # A week leaves the novena out, and its address is the period's.
    html = view |> element("#analytics-period") |> render_change(%{"days" => "7"})
    assert_patch(view, "/admin/analytics?days=7")
    assert html =~ "Chants played"
    refute html =~ "Novena days"

    html = view |> element("#analytics-period") |> render_change(%{"days" => "all"})
    assert html =~ "Novena days"
  end

  test "says so when nothing was counted, and falls back to 30 days", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/admin/analytics?days=9999999999")

    assert html =~ "over 30 days"
    assert html =~ "No Rosaries finished in this period."
    assert html =~ "No devotions counted in this period."
    assert html =~ "No page views in this period."
  end

  test "is reached from the navigation and the dashboard", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/admin")
    assert has_element?(view, ~s(nav a[href="/admin/analytics"]), "Analytics")
    assert has_element?(view, ~s(header a[href="/admin/analytics"]), "Analytics")
  end

  test "is closed to the public" do
    assert {:error, {:redirect, %{to: "/admin/login" <> _}}} =
             live(build_conn(), "/admin/analytics")
  end
end
