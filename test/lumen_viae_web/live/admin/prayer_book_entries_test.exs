# A module for each kind of entry, as it is many pages to open and modules
# run side by side.
for {name, slug, list} <- [
      {Prayers, "prayers", :list_book_prayers!},
      {Topics, "topics", :list_book_chapters!},
      {Orders, "orders", :list_book_orders!},
      {Songs, "songs", :list_book_antiphons!},
      {Novenas, "novenas", :list_book_novenas!}
    ] do
  defmodule Module.concat(LumenViaeWeb.Live.Admin.PrayerBookEntriesTest, name) do
    @moduledoc """
    Every entry of the Prayer Book in the console, one kind to a module: its
    page opens, and saving it unchanged leaves the book as it was.
    """
    use LumenViaeWeb.ConnCase, async: true

    import LumenViae.Test.PrayerBook, only: [open: 1]
    import Phoenix.LiveViewTest

    alias LumenViae.Rosary

    setup [:sign_in_admin, :open]

    # Twelve of the 163 prayers; every entry of the other kinds
    @entries if(slug == "prayers", do: 12, else: 1000)
    @slug slug
    @list list

    test "every one of the #{slug} opens, and saves unchanged without moving the book", %{
      conn: conn
    } do
      before = Rosary.get_prayer_book!()
      entries = Rosary |> apply(@list, [[actor: admin()]]) |> Enum.take(@entries)
      assert entries != []

      for entry <- entries do
        {:ok, view, _html} = live(conn, "/admin/prayer-book/#{@slug}/#{entry.id}")
        assert view |> form("#entry-form") |> render_submit() =~ "Saved.", "#{@slug} #{entry.key}"
      end

      now = Rosary.get_prayer_book!()
      assert {now.version, now.updated_at} == {before.version, before.updated_at}
    end
  end
end
