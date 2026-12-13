defmodule LumenViae.Rosary.BookTest do
  @moduledoc """
  The Prayer Book in the database: brought in from its file without a word
  changed, then edited an entry at a time, each change checked against the
  whole book, kept in its history and given a later date.
  """
  use LumenViaeWeb.ConnCase, async: true

  import LumenViae.Test.PrayerBook

  alias LumenViae.Rosary
  alias LumenViae.Rosary.PaintingSubjects

  describe "bringing the book in" do
    setup :own_tables

    test "serves the same bytes, in English and in Spanish, with the same version and date" do
      before = for lang <- ~w(en es), do: body(lang).resp_body
      refute Rosary.prayer_book_open?()

      assert {:ok, counts} = Rosary.open_prayer_book(actor: admin())

      assert counts == %{
               "prayers" => 163,
               "chapters" => 18,
               "orders" => 11,
               "marian_antiphons" => 4,
               "novenas" => 9
             }

      assert Rosary.prayer_book_open?()
      assert for(lang <- ~w(en es), do: body(lang).resp_body) == before
    end

    test "happens once, and keeps the first words in each history" do
      assert {:ok, _counts} = Rosary.open_prayer_book(actor: admin())
      assert {:error, :already_open} = Rosary.open_prayer_book(actor: admin())

      assert [%{type: :create, by: by, snapshot: %{"key" => "memorare"}}] =
               Rosary.list_history(prayer("memorare"), actor: admin())

      assert by == to_string(admin().email)
    end

    test "is an admin's to do" do
      assert_raise Ash.Error.Forbidden, fn -> Rosary.open_prayer_book() end
      refute Rosary.prayer_book_open?()
    end

    test "comes before any edit" do
      assert refused(
               Rosary.create_book_prayer(%{key: "new", title: "New", english: "Words."},
                 actor: admin()
               )
             ) =~ "not in the database yet"
    end
  end

  describe "an edit" do
    setup :open

    test "reaches the apps, moves the version and the date, and can be undone" do
      before = document()
      memorare = prayer("memorare")

      {:ok, edited} =
        Rosary.update_book_prayer(memorare, %{note: "Said in need."}, actor: admin())

      changed = document()

      assert Enum.find(changed["prayers"], &(&1["id"] == "memorare"))["note"] == "Said in need."
      assert changed["version"] != before["version"]
      assert changed["updated_at"] > before["updated_at"]

      [_edit, first] = Rosary.list_history(edited, actor: admin())
      {:ok, _} = Rosary.restore_version(edited, first.id, actor: admin())

      restored = document()
      assert Map.delete(restored, "updated_at") == Map.delete(before, "updated_at")
      assert restored["updated_at"] > changed["updated_at"]
    end

    test "that changes no word leaves the date alone" do
      before = document()
      memorare = prayer("memorare")

      {:ok, _} = Rosary.update_book_prayer(memorare, %{title: memorare.title}, actor: admin())
      assert document() == before
    end

    test "that would break the book is refused, and nothing is kept" do
      before = document()

      for {attrs, message} <- [
            {%{latin: "Una linea"}, "line for line"},
            {%{origin: nil, origin_credit: true}, "origin"}
          ] do
        assert refused(Rosary.update_book_prayer(prayer("memorare"), attrs, actor: admin())) =~
                 message
      end

      assert document() == before
    end

    test "never changes a key" do
      assert {:error, _} =
               Rosary.update_book_prayer(prayer("memorare"), %{key: "other"}, actor: admin())
    end

    test "is an admin's alone, and history is too" do
      assert {:error, %Ash.Error.Forbidden{}} =
               Rosary.update_book_prayer(prayer("memorare"), %{note: "Mine."})

      assert Rosary.list_history(prayer("memorare")) == []
    end
  end

  describe "a prayer" do
    setup :open

    test "is added, put in a topic, taken out and deleted" do
      {:ok, added} =
        Rosary.create_book_prayer(
          %{key: "test_prayer", title: "A Test", english: "Lord, have mercy."},
          actor: admin()
        )

      assert added.position == 164
      assert PaintingSubjects.known?("prayer:test_prayer")

      [section | _] = chapter("needs").sections

      {:ok, _} =
        Rosary.arrange_book_prayer(chapter("needs"), "test_prayer", section.title, actor: admin())

      assert List.last(hd(entry("chapters", "needs")["sections"])["prayer_ids"]) == "test_prayer"
      assert "test_prayer" in entry("chapters", "needs")["prayer_ids"]

      assert refused(Rosary.delete_book_prayer(added, actor: admin())) =~ "test_prayer"

      {:ok, _} =
        Rosary.arrange_book_prayer(chapter("needs"), "test_prayer", nil, actor: admin())

      before = document()["updated_at"]
      assert {:ok, _} = Rosary.delete_book_prayer(added, actor: admin())
      assert entry("prayers", "test_prayer") == nil
      assert document()["updated_at"] > before
    end

    test "the Rosary or another library page says cannot be deleted" do
      for key <- ~w(hail_mary sub_tuum) do
        assert refused(Rosary.delete_book_prayer(prayer(key), actor: admin())) =~ key
      end
    end

    test "is refused a key already used, or one no app could store" do
      for key <- ["memorare", "Not A Key"] do
        assert {:error, _} =
                 Rosary.create_book_prayer(%{key: key, title: "A", english: "B."},
                   actor: admin()
                 )
      end
    end
  end

  describe "an order" do
    setup :open

    test "takes its prayers in the order given, and only the book's" do
      {:ok, _} =
        Rosary.update_book_order(order("morning"), %{prayer_ids: ~w(our_father hail_mary)},
          actor: admin()
        )

      assert entry("orders", "morning")["prayer_ids"] == ~w(our_father hail_mary)

      assert refused(
               Rosary.update_book_order(order("morning"), %{prayer_ids: ~w(no_such)},
                 actor: admin()
               )
             ) =~ "no_such"
    end
  end
end
