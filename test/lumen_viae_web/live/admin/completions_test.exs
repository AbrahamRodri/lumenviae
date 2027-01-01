defmodule LumenViaeWeb.Live.Admin.CompletionsTest do
  @moduledoc """
  The Completions screen and the report behind it: the figures over a
  period, narrowed by set, surface and aloud, each bar a link to the
  narrower view.
  """
  use LumenViaeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LumenViae.Rosary
  alias LumenViae.Test.Sets
  alias LumenViaeWeb.Live.Admin.Completions

  setup %{conn: conn} do
    {:ok, conn: log_in_admin(conn)}
  end

  defp create_set(name) do
    {:ok, set} =
      Rosary.create_meditation_set(%{name: name, category: "joyful"}, actor: admin())

    Sets.with_meditation(set, %{audio_url: "set.mp3"})
  end

  defp complete(set, context) do
    {:ok, _} = Rosary.record_completion(set.id, context)
  end

  test "a Rosary without a set is counted by its form and named by it", %{conn: conn} do
    set = create_set("Report beside a form #{System.unique_integer([:positive])}")
    complete(set, %{source: "web"})

    {:ok, _} =
      Rosary.record_completion(nil, %{form: "guided", category: "luminous", source: "ios"})

    report = Rosary.completion_report(7, %{}, actor: admin())
    assert report.total == 2
    assert [%{count: 1}] = report.sets
    assert report.forms == %{"meditation_set" => 1, "guided" => 1}

    assert [%{set_name: "Guided Rosary", category: "luminous"}, _] =
             Rosary.get_recent_completions(2, actor: admin())

    {:ok, _view, html} = live(conn, "/admin/completions")
    assert html =~ "Guided Rosary"

    {:ok, _view, html} = live(conn, "/admin")
    assert html =~ "Guided Rosary"
  end

  test "a set built into the app is counted as a set, and named as built in", %{conn: conn} do
    {:ok, _} =
      Rosary.record_completion(nil, %{
        form: "meditation_set",
        category: "joyful",
        source: "ios"
      })

    report = Rosary.completion_report(7, %{}, actor: admin())
    assert report.forms == %{"meditation_set" => 1}
    assert report.sets == []

    assert [%{set_name: "Set built into the app", category: "joyful"}] =
             Rosary.get_recent_completions(1, actor: admin())

    for path <- ["/admin/completions", "/admin"] do
      {:ok, _view, html} = live(conn, path)
      assert html =~ "Set built into the app"
    end

    {:ok, view, _html} = live(conn, "/admin/analytics")
    assert render_async(view) =~ "Meditation set"
  end

  test "the report counts, ranks and narrows" do
    joyful = create_set("Report Joyful #{System.unique_integer([:positive])}")
    other = create_set("Report Other #{System.unique_integer([:positive])}")

    complete(joyful, %{source: "web", prayed_aloud: true, locale: "en-US"})
    complete(joyful, %{source: "ios", prayed_aloud: false})
    complete(other, %{source: "web"})

    report = Rosary.completion_report(7, %{}, actor: admin())
    assert report.total == 3
    assert [%{set_id: id, count: 2}, %{count: 1}] = report.sets
    assert id == joyful.id
    assert report.sources == %{"web" => 2, "ios" => 1}
    assert length(report.by_day) == 7
    assert report.by_day |> Enum.map(& &1.count) |> Enum.sum() == 3
    assert report.hours |> Map.values() |> Enum.sum() == 3
    assert length(report.recent) == 3
    # Today counts only as far as it has gone.
    assert report.elapsed_days > 6 and report.elapsed_days <= 7

    narrowed = Rosary.completion_report(7, %{source: "web"}, actor: admin())
    assert narrowed.total == 2
    assert narrowed.period_total == 3
    assert Rosary.completion_report(7, %{set_id: other.id}, actor: admin()).total == 1
    assert Rosary.completion_report(nil, %{prayed_aloud: true}, actor: admin()).total == 1
    assert Rosary.completion_report(nil, %{}, actor: admin()).by_day == nil
  end

  test "the page draws the period and narrows from the URL", %{conn: conn} do
    set = create_set("Page Set #{System.unique_integer([:positive])}")
    complete(set, %{source: "android"})
    complete(set, %{source: "web"})

    {:ok, _view, html} = live(conn, "/admin/completions")
    assert html =~ "Completions"
    assert html =~ set.name
    assert html =~ "Android app"

    {:ok, view, _html} = live(conn, "/admin/completions?source=android")
    assert has_element?(view, "td", "Android app")
    refute has_element?(view, "td", "Website")
  end

  test "changing a filter patches the URL, leaving out the defaults", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/admin/completions")

    view
    |> form("#completions-filters", %{days: "30", source: "ios", set: "", country: "", aloud: ""})
    |> render_change()

    assert_patch(view, "/admin/completions?source=ios")
  end

  test "a malformed query string falls back to the defaults rather than failing", %{conn: conn} do
    for query <- [
          "days=99999999999",
          "days=-3",
          "source[]=x",
          "set=99999999999999",
          "country=united",
          "aloud=maybe",
          "days[a]=1&set[]=2"
        ] do
      assert {:ok, _view, html} = live(conn, "/admin/completions?" <> query)
      assert html =~ "over 30 days"
    end

    assert Completions.clean(%{"days" => "7", "source" => ["x"], "set" => "abc", "x" => "1"}) ==
             %{"days" => "7"}
  end

  test "a bar's link keeps the other filters" do
    assert Completions.narrow(%{"days" => "7", "source" => "web"}, "set", 12) ==
             "/admin/completions?days=7&set=12&source=web"
  end
end
