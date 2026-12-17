defmodule LumenViae.Rosary.BookFaultsTest do
  @moduledoc """
  What would go wrong for everyone who opens the Prayer Book, refused when
  an admin edits it in the database.
  """
  use LumenViaeWeb.ConnCase, async: true

  import LumenViae.Test.PrayerBook

  alias LumenViae.Rosary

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
        "update library_editions set version = 'older', updated_at = timezone('utc', now()) + interval '1 hour' where document = 'prayer_book_es'"
      )

      assert Rosary.date_prayer_book_spanish(actor: admin()) == :ok
      assert document("es")["updated_at"] > before["updated_at"]
      assert document("en")["updated_at"] == before["updated_at"]
    end
  end
end
