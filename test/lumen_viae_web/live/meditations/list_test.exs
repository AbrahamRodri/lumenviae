defmodule LumenViaeWeb.Live.Meditations.ListTest do
  use LumenViaeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LumenViae.Rosary

  setup %{conn: conn} do
    {:ok, conn: log_in_admin(conn)}
  end

  defp create_mystery(attrs \\ %{}) do
    defaults = %{
      name: "Test Mystery #{System.unique_integer([:positive])}",
      category: "joyful",
      order: System.unique_integer([:positive])
    }

    {:ok, mystery} = Rosary.create_mystery(Map.merge(defaults, attrs), actor: admin())
    mystery
  end

  defp create_meditation(mystery, attrs \\ %{}) do
    defaults = %{content: "Test meditation content", mystery_id: mystery.id}
    {:ok, meditation} = Rosary.create_meditation(Map.merge(defaults, attrs), actor: admin())
    meditation
  end

  defp create_set(attrs \\ %{}) do
    defaults = %{name: "Test Set #{System.unique_integer([:positive])}", category: "joyful"}
    {:ok, set} = Rosary.create_meditation_set(Map.merge(defaults, attrs), actor: admin())
    set
  end

  test "requires an admin session", %{conn: _conn} do
    conn = build_conn()
    assert {:error, {:redirect, %{to: "/admin/login"}}} = live(conn, "/admin/meditations")
  end

  test "lists meditations with status badges", %{conn: conn} do
    mystery = create_mystery(%{name: "Mystery Alpha"})
    create_meditation(mystery, %{author: "Fulton Sheen"})

    {:ok, _view, html} = live(conn, "/admin/meditations")

    assert html =~ "Mystery Alpha"
    assert html =~ "Fulton Sheen"
    assert html =~ "No audio"
    assert html =~ "Not in a set"
  end

  test "a long list is shown a page at a time", %{conn: conn} do
    mystery = create_mystery()
    for n <- 1..55, do: create_meditation(mystery, %{title: "Paged #{n}", author: "Pager"})

    {:ok, view, html} = live(conn, "/admin/meditations?q=Paged")

    assert length(Regex.scan(~r/Paged \d+/, html) |> Enum.uniq()) == 50
    assert view |> element("#meditations-pages") |> render() =~ "1-50 of 55"
    assert has_element?(view, "#meditations-pages", "Page 1 of 2")

    html = view |> element("#meditations-pages a", "Next") |> render_click()

    assert length(Regex.scan(~r/Paged \d+/, html) |> Enum.uniq()) == 5
    assert has_element?(view, "#meditations-pages", "51-55 of 55")
    assert_patched(view, "/admin/meditations?q=Paged&page=2")

    # A page past the end is the last one, and a short list has no pager.
    {:ok, view, _html} = live(conn, "/admin/meditations?q=Paged&page=9")
    assert has_element?(view, "#meditations-pages", "Page 2 of 2")

    {:ok, view, _html} = live(conn, "/admin/meditations?q=Paged+55")
    refute has_element?(view, "#meditations-pages")
  end

  # Assertions use meditation titles: mystery and set names also appear in the
  # filter dropdown options, so they match every page render.
  test "status filter in the URL narrows the list to archived meditations", %{conn: conn} do
    mystery = create_mystery()
    create_meditation(mystery, %{title: "Title Active"})
    archived = create_meditation(mystery, %{title: "Title Archived"})
    {:ok, _} = Rosary.archive_meditation(archived, actor: admin())

    {:ok, _view, html} = live(conn, "/admin/meditations?status=archived")

    assert html =~ "Title Archived"
    refute html =~ "Title Active"
  end

  test "audio filter narrows to meditations missing audio", %{conn: conn} do
    mystery = create_mystery()
    create_meditation(mystery, %{title: "Title Voiced", audio_url: "voiced.mp3"})
    create_meditation(mystery, %{title: "Title Silent"})

    {:ok, _view, html} = live(conn, "/admin/meditations?audio=without")

    assert html =~ "Title Silent"
    refute html =~ "Title Voiced"
  end

  test "audio filter narrows to meditations missing a narration voice", %{conn: conn} do
    mystery = create_mystery()
    partial = create_meditation(mystery, %{title: "Title Partial", audio_url: "partial.mp3"})
    whole = create_meditation(mystery, %{title: "Title Whole", audio_url: "whole.mp3"})

    for voice <- LumenViae.Rosary.Voices.list() do
      {:ok, _} =
        Rosary.record_narration(whole, voice.slug, "voices/#{voice.slug}/w.mp3", actor: admin())
    end

    assert partial.id in Rosary.meditation_ids_missing_a_voice(actor: admin())

    {:ok, _view, html} = live(conn, "/admin/meditations?audio=missing_voice")

    assert html =~ "Title Partial"
    refute html =~ "Title Whole"
  end

  test "set filter supports membership and none", %{conn: conn} do
    mystery = create_mystery()
    in_set = create_meditation(mystery, %{title: "Title Grouped"})
    create_meditation(mystery, %{title: "Title Orphan"})
    set = create_set()
    {:ok, _} = Rosary.add_meditation_to_set(set.id, in_set.id, 1, actor: admin())

    {:ok, _view, html} = live(conn, "/admin/meditations?set=none")
    assert html =~ "Title Orphan"
    refute html =~ "Title Grouped"

    {:ok, _view, html} = live(conn, "/admin/meditations?set=#{set.id}")
    assert html =~ "Title Grouped"
    refute html =~ "Title Orphan"
  end

  test "changing a filter patches the URL", %{conn: conn} do
    mystery = create_mystery()
    create_meditation(mystery, %{content: "Consider the humility of Mary"})

    {:ok, view, _html} = live(conn, "/admin/meditations")

    view
    |> element("form[phx-change=update_filters]")
    |> render_change(%{"q" => "humility", "status" => "active"})

    # "active" is the list's default, so it is left out of the URL - the
    # query string carries what differs from the default view, not the whole
    # form.
    assert_patch(view, "/admin/meditations?q=humility")

    view
    |> element("form[phx-change=update_filters]")
    |> render_change(%{"q" => "humility", "status" => "archived"})

    assert_patch(view, "/admin/meditations?q=humility&status=archived")
  end

  test "the list shows active meditations by default", %{conn: conn} do
    mystery = create_mystery()
    create_meditation(mystery, %{title: "Title Active"})
    archived = create_meditation(mystery, %{title: "Title Archived"})
    {:ok, _} = Rosary.archive_meditation(archived, actor: admin())

    {:ok, _view, html} = live(conn, "/admin/meditations")
    assert html =~ "Title Active"
    refute html =~ "Title Archived"

    {:ok, _view, html} = live(conn, "/admin/meditations?status=all")
    assert html =~ "Title Active"
    assert html =~ "Title Archived"
  end

  test "search matches content text", %{conn: conn} do
    mystery = create_mystery()
    create_meditation(mystery, %{title: "Title Match", content: "Consider the humility of Mary"})
    create_meditation(mystery, %{title: "Title Other", content: "A different passage"})

    {:ok, _view, html} = live(conn, "/admin/meditations?q=humility")

    assert html =~ "Title Match"
    refute html =~ "Title Other"
  end

  # Archiving from the default view takes the row out of it, which is the
  # point - so the restore leg is driven from the archived view.
  test "archive and unarchive from the list", %{conn: conn} do
    mystery = create_mystery()
    meditation = create_meditation(mystery, %{title: "Title Archivable"})

    {:ok, view, _html} = live(conn, "/admin/meditations")

    html =
      view
      |> element("button[phx-click=archive_meditation][phx-value-id='#{meditation.id}']")
      |> render_click()

    assert Rosary.get_meditation!(meditation.id, actor: admin()).archived_at
    refute html =~ "Title Archivable"

    {:ok, archived_view, html} = live(conn, "/admin/meditations?status=archived")
    assert html =~ "Title Archivable"

    archived_view
    |> element("button[phx-click=unarchive_meditation][phx-value-id='#{meditation.id}']")
    |> render_click()

    refute Rosary.get_meditation!(meditation.id, actor: admin()).archived_at
  end

  test "bulk archive applies to all shown meditations", %{conn: conn} do
    mystery = create_mystery()
    first = create_meditation(mystery)
    second = create_meditation(mystery)

    {:ok, view, _html} = live(conn, "/admin/meditations")

    view |> element("button[phx-click=select_all_shown]") |> render_click()
    html = view |> element("button[phx-click=bulk_archive]") |> render_click()

    assert html =~ "2 meditations archived."
    assert Rosary.get_meditation!(first.id, actor: admin()).archived_at
    assert Rosary.get_meditation!(second.id, actor: admin()).archived_at
  end

  test "bulk delete permanently removes selected meditations, including set members", %{
    conn: conn
  } do
    mystery = create_mystery()
    in_set = create_meditation(mystery)
    orphan = create_meditation(mystery)
    set = create_set()
    {:ok, _} = Rosary.add_meditation_to_set(set.id, in_set.id, 1, actor: admin())

    {:ok, view, _html} = live(conn, "/admin/meditations")

    view |> element("button[phx-click=select_all_shown]") |> render_click()
    html = view |> element("button[phx-click=bulk_delete]") |> render_click()

    assert html =~ "2 meditations permanently deleted."
    assert Rosary.list_meditations!(actor: admin()) == []
    assert Rosary.get_meditation_set!(set.id, actor: admin()).meditations == []
    assert orphan.id
  end

  test "bulk delete only removes the selected meditation", %{conn: conn} do
    mystery = create_mystery()
    doomed = create_meditation(mystery, %{title: "Title Doomed"})
    survivor = create_meditation(mystery, %{title: "Title Survivor"})

    {:ok, view, _html} = live(conn, "/admin/meditations")

    view
    |> element("input[type=checkbox][phx-value-id='#{doomed.id}']")
    |> render_click()

    html = view |> element("button[phx-click=bulk_delete]") |> render_click()

    assert html =~ "1 meditation permanently deleted."
    refute html =~ "Title Doomed"
    assert html =~ "Title Survivor"
    assert Rosary.get_meditation!(survivor.id, actor: admin())
    assert {:error, %Ash.Error.Invalid{}} = Rosary.get_meditation(doomed.id, actor: admin())
  end
end
