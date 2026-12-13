defmodule LumenViae.Rosary.BookPartsTest do
  @moduledoc """
  A novena and a topic of the Prayer Book in the database, whose parts are
  reworded and moved with their translations kept beside them.
  """
  use LumenViaeWeb.ConnCase, async: true

  import LumenViae.Test.PrayerBook

  alias LumenViae.Rosary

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
end
