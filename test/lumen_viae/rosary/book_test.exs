defmodule LumenViae.Rosary.BookTest do
  @moduledoc """
  The Prayer Book in the database: brought in from its file without a word
  changed, then edited an entry at a time, each change checked against the
  whole book, kept in its history and given a later date.

  In the `:prayer_book` group: bringing the book in writes every entry's
  fixed key, so two modules doing it at once wait on each other's unique
  keys, or deadlock. The group runs them one at a time, beside every other
  async module.
  """
  use LumenViaeWeb.ConnCase, async: true, group: :prayer_book

  import LumenViaeWeb.JsonApiHelpers

  alias LumenViae.Rosary
  alias LumenViae.Rosary.PaintingSubjects

  @sections "version,updated_at,prayers,chapters,orders,marian_antiphons,novenas,translations,novena_translations,chapter_translations"

  defp body(lang),
    do: build_conn() |> get_v2("/prayer-book?lang=#{lang}&fields[prayer_book]=#{@sections}")

  defp document(lang \\ "en"),
    do: lang |> body() |> v2_response(200) |> get_in(["data", "attributes"])

  defp entry(section, id), do: Enum.find(document()[section], &(&1["id"] == id))
  defp by_key(entries, key), do: Enum.find(entries, &(&1.key == key))
  defp prayer(key), do: Rosary.list_book_prayers!(actor: admin()) |> by_key(key)
  defp chapter(key), do: Rosary.list_book_chapters!(actor: admin()) |> by_key(key)
  defp order(key), do: Rosary.list_book_orders!(actor: admin()) |> by_key(key)
  defp novena(key), do: Rosary.list_book_novenas!(actor: admin()) |> by_key(key)

  defp refused({:error, error}), do: Rosary.error_summary(error)

  defp open(_context), do: LumenViae.Test.PrayerBook.open!()

  describe "bringing the book in" do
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

  describe "a novena" do
    setup :open

    test "reworded in one part says the new words every day, and its twin with it" do
      novena = novena("st_jude")

      part =
        novena.days
        |> Enum.flat_map(& &1.parts)
        |> Enum.filter(& &1.text)
        |> Enum.frequencies()
        |> Enum.max_by(&elem(&1, 1))
        |> elem(0)

      {:ok, _} =
        Rosary.reword_novena_part(novena, %{part_id: part.id, text: "St. Jude, pray for us all."},
          actor: admin()
        )

      said =
        for day <- entry("novenas", "st_jude")["days"],
            said <- day["parts"],
            said["id"] == part.id,
            do: said["text"]

      assert Enum.uniq(said) == ["St. Jude, pray for us all."]

      twin = entry("prayers", novena.prayer_id)["english"]
      assert twin =~ "St. Jude, pray for us all."
      refute twin =~ part.text

      assert [%{action: :follow_novena}, _] =
               Rosary.list_history(prayer(novena.prayer_id), actor: admin())
    end

    test "whose twin would lose its words is refused" do
      twin = prayer("st_jude_novena")

      assert refused(Rosary.update_book_prayer(twin, %{english: "Short."}, actor: admin())) =~
               "st_jude"
    end

    test "given fewer days is served in English until its Spanish fits" do
      novena = novena("st_jude")
      ids = fn -> Enum.map(document("es")["novena_translations"], & &1["id"]) end
      assert "st_jude" in ids.()

      {:ok, _} =
        Rosary.update_book_novena(novena, %{days: Enum.take(novena.days, 8)}, actor: admin())

      assert entry("novenas", "st_jude")["length"] == 8
      refute "st_jude" in ids.()
    end
  end

  describe "a topic" do
    setup :open

    test "keeps the Spanish of a section renamed, and reads a new one in English" do
      titles = fn ->
        Enum.find(document("es")["chapter_translations"], &(&1["id"] == "penance"))[
          "section_titles"
        ]
      end

      spanish = titles.()
      [first | rest] = chapter("penance").sections

      {:ok, _} =
        Rosary.update_book_chapter(
          chapter("penance"),
          %{sections: [%{first | title: "Renamed"} | rest]},
          actor: admin()
        )

      assert titles.() == spanish

      {:ok, _} =
        Rosary.update_book_chapter(
          chapter("penance"),
          %{sections: chapter("penance").sections ++ [%{first | title: "Added"}]},
          actor: admin()
        )

      assert List.last(titles.()) == "Added"
      assert length(titles.()) == length(spanish) + 1
    end
  end

  describe "a fault the book would show everyone" do
    setup :open

    test "an edit of a record changed since it was read is refused, not written over it" do
      stale = chapter("needs")
      section = hd(stale.sections).title
      {:ok, _} = Rosary.arrange_book_prayer(stale, "memorare", section, actor: admin())

      assert refused(Rosary.arrange_book_prayer(stale, "anima_christi", section, actor: admin())) =~
               "changed since you opened it"

      assert "memorare" in hd(chapter("needs").sections).prayer_ids
    end

    test "a novena's feast falls every year" do
      assert refused(
               Rosary.update_book_novena(
                 novena("st_jude"),
                 %{feast: %{kind: "fixed", month: 2, day: 29}},
                 actor: admin()
               )
             ) =~ "not a date every year has"
    end

    test "a topic keeps its name, and an order a prayer" do
      assert refused(Rosary.update_book_chapter(chapter("needs"), %{topic: nil}, actor: admin())) =~
               "topic is required"

      assert refused(
               Rosary.update_book_order(order("morning"), %{prayer_ids: []}, actor: admin())
             ) =~
               "at least one prayer"
    end

    test "a prayer How to Pray opens cannot be deleted" do
      for chapter <- Rosary.list_book_chapters!(actor: admin()),
          "requiem_aeternam" in Enum.flat_map(chapter.sections, & &1.prayer_ids) do
        {:ok, _} = Rosary.arrange_book_prayer(chapter, "requiem_aeternam", nil, actor: admin())
      end

      assert refused(Rosary.delete_book_prayer(prayer("requiem_aeternam"), actor: admin())) =~
               "How to Pray opens the prayer requiem_aeternam"
    end

    test "parts that say the same words are reworded one at a time" do
      words = fn ->
        for day <- novena("sacred_heart").days, part <- day.parts, part.text, into: %{} do
          {part.id, part.text}
        end
      end

      before = words.()

      {:ok, _} =
        Rosary.reword_novena_part(
          novena("sacred_heart"),
          %{part_id: "sacred_heart_trust_2", text: before["sacred_heart_trust_2"] <> " Amen."},
          actor: admin()
        )

      assert words.() == Map.update!(before, "sacred_heart_trust_2", &(&1 <> " Amen."))

      twin = prayer(novena("sacred_heart").prayer_id).english
      old = before["sacred_heart_trust_2"]
      assert length(String.split(twin, old)) == 4
      assert length(String.split(twin, old <> " Amen.")) == 2
    end

    test "a twin's whole text, when given, is kept as given" do
      novena = novena("st_jude")
      part = novena.days |> Enum.flat_map(& &1.parts) |> Enum.find(& &1.text)
      longer = part.text <> " Amen, amen."
      english = String.replace(prayer(novena.prayer_id).english, part.text, longer)

      {:ok, _} =
        Rosary.reword_novena_part(
          novena,
          %{part_id: part.id, text: longer, twin_english: english},
          actor: admin()
        )

      assert prayer(novena.prayer_id).english == english
    end

    test "a section moved and renamed keeps its own Spanish" do
      titles = fn ->
        Enum.find(document("es")["chapter_translations"], &(&1["id"] == "penance"))[
          "section_titles"
        ]
      end

      [spanish | others] = titles.()
      [first | rest] = chapter("penance").sections

      {:ok, _} =
        Rosary.update_book_chapter(
          chapter("penance"),
          %{sections: rest ++ [%{first | title: "Renamed"}]},
          actor: admin()
        )

      assert titles.() == others ++ [spanish]
    end

    test "a step of a larger write is refused on its own, and no topic can be deleted" do
      assert_raise Ash.Error.Invalid, ~r/only as a part of another change/, fn ->
        Ash.update!(prayer("memorare"), %{english: "One."},
          action: :follow_novena,
          actor: admin()
        )
      end

      for entry <- [chapter("needs"), hd(Rosary.list_book_antiphons!(actor: admin()))] do
        refute Ash.Resource.Info.primary_action(entry.__struct__, :destroy)
      end
    end

    test "Spanish shipped after an edit has a date later than that edit's" do
      {:ok, _} = Rosary.update_book_prayer(prayer("memorare"), %{note: "Now."}, actor: admin())
      before = document("es")
      assert Rosary.date_prayer_book_spanish(actor: admin()) == :ok
      assert document("es") == before

      # As the last release's words would have left it.
      LumenViae.Repo.query!(
        "update library_editions set version = 'older', updated_at = now() + interval '1 hour' where document = 'prayer_book_es'"
      )

      assert Rosary.date_prayer_book_spanish(actor: admin()) == :ok
      assert document("es")["updated_at"] > before["updated_at"]
      assert document("en")["updated_at"] == before["updated_at"]
    end
  end
end
