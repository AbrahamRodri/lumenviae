defmodule LumenViaeWeb.Live.Admin.PrayerBookTest do
  @moduledoc """
  The Prayer Book in the console: brought in once, then each kind of entry
  edited on its page, refused in words when the book would break.

  In the `:prayer_book` group, as `LumenViae.Rosary.BookTest` says why.
  """
  use LumenViaeWeb.ConnCase, async: true, group: :prayer_book

  import Phoenix.LiveViewTest

  alias LumenViae.Rosary

  setup :sign_in_admin

  defp open(_context), do: LumenViae.Test.PrayerBook.open!()

  defp by_key(entries, key), do: Enum.find(entries, &(&1.key == key))
  defp prayer(key), do: Rosary.list_book_prayers!(actor: admin()) |> by_key(key)
  defp topic(key), do: Rosary.list_book_chapters!(actor: admin()) |> by_key(key)
  defp order(key), do: Rosary.list_book_orders!(actor: admin()) |> by_key(key)
  defp novena(key), do: Rosary.list_book_novenas!(actor: admin()) |> by_key(key)

  defp page(conn, slug, entry) do
    {:ok, view, html} = live(conn, "/admin/prayer-book/#{slug}/#{entry.id}")
    {view, html}
  end

  test "the book is brought in from the page, once", %{conn: conn} do
    {:ok, view, html} = live(conn, "/admin/prayer-book")
    assert html =~ "Bring the book in"
    refute has_element?(view, "#prayers")

    assert view |> element("#open-book button") |> render_click() =~ "163 prayers"
    refute has_element?(view, "#open-book")
    assert has_element?(view, "#prayers a", "Memorare")
  end

  describe "with the book in" do
    setup :open

    test "each tab lists its part, and prayers are searched", %{conn: conn} do
      for {tab, name} <- [topics: "Confession", orders: "Morning Prayers", novenas: "Jude"] do
        {:ok, view, _html} = live(conn, "/admin/prayer-book?tab=#{tab}")
        assert has_element?(view, "##{tab} a", name)
      end

      {:ok, view, _html} = live(conn, "/admin/prayer-book")
      view |> form("#prayer-search", q: "memorare") |> render_change()
      assert has_element?(view, "#prayers a", "Memorare")
      refute has_element?(view, "#prayers a", "Our Father")
    end

    test "every entry's page opens, and saves unchanged without moving the book", %{conn: conn} do
      before = Rosary.get_prayer_book!()

      for {slug, entries} <- [
            {"prayers", Enum.take(Rosary.list_book_prayers!(actor: admin()), 12)},
            {"topics", Rosary.list_book_chapters!(actor: admin())},
            {"orders", Rosary.list_book_orders!(actor: admin())},
            {"songs", Rosary.list_book_antiphons!(actor: admin())},
            {"novenas", Rosary.list_book_novenas!(actor: admin())}
          ],
          entry <- entries do
        {view, _html} = page(conn, slug, entry)
        assert view |> form("#entry-form") |> render_submit() =~ "Saved.", "#{slug} #{entry.key}"
      end

      now = Rosary.get_prayer_book!()
      assert {now.version, now.updated_at} == {before.version, before.updated_at}
    end

    test "a prayer is edited, refused when its Latin no longer pairs, and put back", context do
      {view, _html} = page(context.conn, "prayers", prayer("memorare"))

      assert view |> form("#entry-form", entry: %{latin: "Una"}) |> render_submit() =~
               "pair line for line"

      view
      |> form("#entry-form",
        entry: %{note: "Said in need.", latin: prayer("memorare").latin, search_words: "a, b"}
      )
      |> render_submit()

      assert %{note: "Said in need.", search_words: ["a", "b"]} = prayer("memorare")

      view |> element("button[phx-click=restore_version]") |> render_click()
      refute prayer("memorare").note == "Said in need."
    end

    test "a prayer is added, put under a topic, taken out and deleted", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/admin/prayer-book/prayers/new")

      {:ok, view, html} =
        view
        |> form("#entry-form",
          entry: %{key: "test_prayer", title: "A Test", english: "Lord, hear.\r\nLord, help."}
        )
        |> render_submit()
        |> follow_redirect(conn)

      assert html =~ "Under no topic yet"
      assert prayer("test_prayer").english == "Lord, hear.\nLord, help."

      view |> form("#put-in-topic", place: "#{topic("needs").id}:0") |> render_submit()
      assert "test_prayer" in hd(topic("needs").sections).prayer_ids

      assert view |> element("#entry-form button", "Delete") |> render_click() =~ "Not deleted"

      view |> element("#printed-in button", "Take out") |> render_click()
      view |> element("#entry-form button", "Delete") |> render_click()
      assert prayer("test_prayer") == nil
    end

    test "an order's prayers are added, moved and taken out, then saved", %{conn: conn} do
      [first, second | rest] = order("morning").prayer_ids
      {view, _html} = page(conn, "orders", order("morning"))

      view
      |> element("button[phx-click=move][phx-value-at='0'][phx-value-by='1']")
      |> render_click()

      view
      |> element("button[phx-click=take_out][phx-value-at='#{length(rest) + 1}']")
      |> render_click()

      view
      |> form("#entry-form", add: %{"0" => "memorare"})
      |> render_change(%{"_target" => ["add", "0"]})

      view |> form("#entry-form", entry: %{title: "At Dawn"}) |> render_submit()

      assert %{title: "At Dawn", prayer_ids: ids} = order("morning")
      assert ids == [second, first] ++ Enum.drop(rest, -1) ++ ["memorare"]
    end

    test "a topic's section is renamed, added and removed", %{conn: conn} do
      count = length(topic("penance").sections)
      {view, _html} = page(conn, "topics", topic("penance"))

      view |> element("button", "Add a section") |> render_click()

      view
      |> form("#entry-form", add: %{"#{count}" => "memorare"})
      |> render_change(%{"_target" => ["add", "#{count}"]})

      view
      |> form("#entry-form", entry: %{list_titles: %{"0" => "First", "#{count}" => "Last"}})
      |> render_submit()

      sections = topic("penance").sections
      assert hd(sections).title == "First"
      assert %{title: "Last", prayer_ids: ["memorare"]} = List.last(sections)

      view |> element("#list-#{count} button", "Remove section") |> render_click()
      view |> form("#entry-form") |> render_submit()
      assert length(topic("penance").sections) == count
    end

    test "a novena's feast, day titles, chants and words are edited", %{conn: conn} do
      novena = novena("st_jude")
      {view, _html} = page(conn, "novenas", novena)

      view
      |> form("#entry-form", entry: %{feast: %{kind: "easter"}})
      |> render_change()

      view
      |> form("#entry-form",
        entry: %{
          feast: %{kind: "easter", days_from_easter: 49},
          day_titles: %{"1" => "The first"}
        }
      )
      |> render_submit()

      assert %{feast: %{kind: "easter", days_from_easter: 49}, days: [%{title: "The first"} | _]} =
               novena("st_jude")

      part = novena.days |> Enum.flat_map(& &1.parts) |> Enum.find(& &1.text)

      assert view
             |> form("#part-#{part.id}", part: %{text: "Pray for us."})
             |> render_submit() =~ "every day"

      assert prayer(novena.prayer_id).english =~ "Pray for us."
    end

    test "what is typed and not saved outlives a save elsewhere on the page", %{conn: conn} do
      {view, _html} = page(conn, "prayers", prayer("memorare"))
      view |> form("#entry-form", entry: %{note: "Half written"}) |> render_change()
      view |> form("#put-in-topic", place: "#{topic("needs").id}:0") |> render_submit()
      assert has_element?(view, "#entry-form textarea", "Half written")

      novena = novena("st_jude")

      [part, other | _] =
        novena.days
        |> Enum.flat_map(& &1.parts)
        |> Enum.filter(& &1.text)
        |> Enum.uniq_by(& &1.id)

      {view, _html} = page(conn, "novenas", novena)

      view
      |> form("#entry-form", entry: %{note: "Half written", day_titles: %{"2" => "Second"}})
      |> render_change()

      view |> form("#part-#{other.id}", part: %{text: "Typed, not saved."}) |> render_change()
      view |> form("#part-#{part.id}", part: %{text: part.text <> " Amen."}) |> render_submit()

      assert has_element?(view, "#entry-form textarea", "Half written")
      assert has_element?(view, "#day-titles input[value=Second]")
      assert has_element?(view, "#part-#{other.id} textarea", "Typed, not saved.")

      assert view |> form("#entry-form") |> render_submit() =~ "Saved."
      assert %{note: "Half written", days: [_, %{title: "Second"} | _]} = novena("st_jude")
    end

    test "an unknown kind, and a new topic, are not found", %{conn: conn} do
      for path <- ~w(nothing/1 topics/new) do
        assert_raise LumenViaeWeb.NotFoundError, fn ->
          live(conn, "/admin/prayer-book/#{path}")
        end
      end
    end
  end
end
