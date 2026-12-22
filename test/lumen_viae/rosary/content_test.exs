defmodule LumenViae.Rosary.ContentTest do
  use ExUnit.Case, async: true

  alias LumenViae.Rosary.{Content, PrayerAudio}

  # Every file in priv/rosary_content/, with each {updated_at, version} it
  # has been served at, oldest first. Change a content file: bump its
  # updated_at and add the new {updated_at, version} at the end of its list
  # here. The dates must increase, so a changed file is always dated.
  @history %{
    "prayers.json" => [
      {~U[2026-10-03 00:00:00Z], "6d3c6b121b21ec9e"}
    ],
    "script.json" => [
      {~U[2026-10-04 02:04:00Z], "7346f03c03ccaa1c"}
    ],
    "learn.json" => [
      {~U[2026-10-04 02:00:00Z], "b9f196b7c33f956f"},
      {~U[2026-10-28 21:30:00Z], "0c83f55cfc294899"}
    ],
    "guided_rosary.json" => [
      {~U[2026-10-04 02:00:00Z], "6dfea61161cb95e7"}
    ],
    "quotes.json" => [
      {~U[2026-10-04 02:40:00Z], "c50e8791990eed94"},
      {~U[2026-11-04 15:05:00Z], "e7c224fb4a191e55"},
      {~U[2026-11-05 01:48:00Z], "dc48dcacca94f0f5"},
      {~U[2026-12-14 16:55:00Z], "eeb36d5c782361a0"},
      {~U[2026-12-21 23:45:00Z], "cafdf6b05cb6d309"},
      {~U[2026-12-22 03:00:00Z], "eeb36d5c782361a0"}
    ],
    "milestones.json" => [
      {~U[2026-10-04 02:40:00Z], "bc067fe6f1791726"},
      {~U[2026-10-28 04:30:00Z], "bf72d06d8abbfd97"}
    ],
    "reminders.json" => [
      {~U[2026-10-04 02:40:00Z], "68b372df464d99f8"}
    ],
    "forms.json" => [
      {~U[2026-10-04 02:40:00Z], "a2b84f3cc5c62f33"},
      {~U[2026-10-14 16:00:00Z], "91bafdd07bfc9b87"}
    ]
  }

  # The Spanish file, outside @history because it is outside
  # Content.files/0: the English document's date is the latest of those
  # alone. Change es/prayers.json the same way.
  @spanish_history %{
    "es/prayers.json" => [
      {~U[2026-11-02 23:00:00Z], "c5fc5ae325922a61"},
      {~U[2026-11-03 03:00:00Z], "eb7de5487f2c29f6"}
    ],
    "es/quotes.json" => [
      {~U[2026-11-03 16:05:00Z], "f7cc8230d8091b01"},
      {~U[2026-11-03 16:14:00Z], "47b4a5749588512e"},
      {~U[2026-11-04 15:05:00Z], "e12d708685dfde1e"},
      {~U[2026-12-14 16:55:00Z], "e6c935c1dcd86f94"},
      {~U[2026-12-21 23:45:00Z], "f4be59e877afb282"},
      {~U[2026-12-22 03:00:00Z], "e6c935c1dcd86f94"}
    ]
  }

  @prayer_ids ~w(sign_of_cross apostles_creed our_father hail_mary glory_be fatima_prayer hail_holy_queen rosary_closing_prayer act_of_contrition sorrows_closing_prayer memorare st_michael_prayer)

  describe "the content files" do
    test "every file has a history here, and every history names a file" do
      assert Enum.map(Content.files(), & &1.name) |> Enum.sort() ==
               Map.keys(@history) |> Enum.sort()
    end

    test "every file is dated and versioned as its history last records it" do
      for %{name: name, updated_at: updated_at, version: version} <- Content.files() do
        {pinned_at, pinned_version} = List.last(@history[name])

        assert {updated_at, version} == {pinned_at, pinned_version}, """
        priv/rosary_content/#{name} changed (now #{DateTime.to_iso8601(updated_at)}, #{version}).
        Change a content file: bump its updated_at and the pinned version in
        test/lumen_viae/rosary/content_test.exs, adding
          {~U[#{Calendar.strftime(updated_at, "%Y-%m-%d %H:%M:%SZ")}], "#{version}"}
        at the end of its @history list. The date must be later than the last one there.
        """
      end
    end

    test "a file's dates increase and its version changes with each" do
      for {name, entries} <- @history,
          [{at_a, version_a}, {at_b, version_b}] <- Enum.chunk_every(entries, 2, 1, :discard) do
        assert DateTime.compare(at_a, at_b) == :lt, "#{name}: #{at_b} is not later than #{at_a}"
        refute version_a == version_b, "#{name}: #{at_b} repeats the version of #{at_a}"
      end
    end

    test "the document's date is the latest file's" do
      assert Content.updated_at() ==
               Content.files() |> Enum.map(& &1.updated_at) |> Enum.max(DateTime)
    end
  end

  describe "prayers" do
    test "the twelve prayers, in the order they are said" do
      assert Content.prayer_ids() == @prayer_ids
      assert Enum.map(Content.prayers(), & &1["id"]) == @prayer_ids
    end

    test "the spoken Rosary says the same prayers, in the same order" do
      assert PrayerAudio.prayer_ids() == @prayer_ids
    end

    test "each prayer's English and Latin have the same number of lines" do
      for %{"id" => id, "text" => %{"en" => en, "la" => la}} <- Content.prayers() do
        assert length(en) == length(la), "#{id}: #{length(en)} English lines, #{length(la)} Latin"

        assert Enum.all?(en ++ la, &(is_binary(&1) and String.trim(&1) != "")),
               "#{id} has a blank line"
      end
    end

    test "each prayer has a title in both languages and a known group" do
      for %{"id" => id, "group" => group, "title" => %{"en" => en, "la" => la}} <-
            Content.prayers() do
        assert group in Content.groups(), "#{id}'s group #{group}"
        assert en != "" and la != ""
      end

      groups = Map.new(Content.prayers(), &{&1["id"], &1["group"]})

      assert Enum.filter(@prayer_ids, &(groups[&1] == "chaplet")) ==
               ~w(act_of_contrition sorrows_closing_prayer)

      assert Enum.filter(@prayer_ids, &(groups[&1] == "after")) == ~w(memorare st_michael_prayer)
    end

    test "a rubric stays in its brackets, in both languages" do
      closing = Content.prayer("rosary_closing_prayer")

      assert hd(closing["text"]["en"]) == "[Let us pray.]"
      assert hd(closing["text"]["la"]) == "[Oremus.]"
    end

    test "a prayer is found by its id" do
      assert %{"title" => %{"en" => "The Hail Mary", "la" => "Ave Maria"}} =
               Content.prayer("hail_mary")

      assert Content.prayer("ave_regina") == nil
    end
  end

  describe "in Spanish" do
    test "the Spanish file is dated and versioned as its history last records it" do
      assert Enum.map(Content.spanish_files(), & &1.name) == Map.keys(@spanish_history)

      for %{name: name, updated_at: updated_at, version: version} <- Content.spanish_files() do
        assert {updated_at, version} == List.last(@spanish_history[name]), """
        priv/rosary_content/#{name} changed (now #{DateTime.to_iso8601(updated_at)}, #{version}).
        Bump its updated_at and add
          {~U[#{Calendar.strftime(updated_at, "%Y-%m-%d %H:%M:%SZ")}], "#{version}"}
        at the end of its @spanish_history list.
        """
      end
    end

    test "the Seven Sorrows closing prayer: Abraham's text, completed to match the English" do
      %{"title" => %{"es" => title}, "text" => %{"es" => lines, "en" => english}} =
        Enum.find(Content.prayers("es"), &(&1["id"] == "sorrows_closing_prayer"))

      assert title == "Oración final de los Siete Dolores"
      assert length(lines) == length(english)

      # The versicle and "ahora y en la hora de nuestra muerte," are the
      # team's; the rest is as Abraham supplied it, 3 Nov 2026, but for the
      # final period (SOURCES.md).
      assert lines == [
               "Ruega por nosotros, Virgen dolorosísima,",
               "para que seamos dignos de alcanzar las promesas de Cristo.",
               "[Oremos.]",
               "Te rogamos, Señor nuestro Jesucristo, ahora y en la hora de nuestra muerte,",
               "que interceda ante tu clemencia la bienaventurada Virgen María tu Madre,",
               "cuya alma atravesó la espada de dolor en la hora de tu Pasión.",
               "Lo pedimos por ti, oh Jesucristo, Salvador del mundo,",
               "que vives y reinas con el Padre y el Espíritu Santo,",
               "por los siglos de los siglos. Amén."
             ]
    end

    test "only a prayer partly in the team's own translation is marked ai_translated" do
      marked = for %{"ai_translated" => true, "id" => id} <- Content.prayers("es"), do: id
      assert marked == ["sorrows_closing_prayer"]

      for prayer <- Content.prayers("es"), prayer["id"] not in marked do
        refute Map.has_key?(prayer, "ai_translated"), prayer["id"]
      end

      for prayer <- Content.prayers(), do: refute(Map.has_key?(prayer, "ai_translated"))
    end

    test "lang reads es and its regions as Spanish, and anything else as English" do
      for lang <- ["es", "ES", "es-MX", "es_419", "es-ES"],
          do: assert(Content.language(lang) == "es")

      for lang <- [nil, "", "en", "en-US", "fr", "spanish", "e", 7],
          do: assert(Content.language(lang) == "en")
    end

    test "English is the document as it was, with no Spanish in it" do
      assert Content.prayers("en") == Content.prayers()
      assert Content.document("en") == Content.document()
      assert Content.updated_at("en") == Content.updated_at()

      for %{"title" => title, "text" => text} <- Content.prayers() do
        assert Map.keys(title) |> Enum.sort() == ["en", "la"]
        assert Map.keys(text) |> Enum.sort() == ["en", "la"]
      end
    end

    test "every prayer has its own Spanish beside the English and Latin, unchanged" do
      spanish = Content.prayers("es")

      assert Enum.map(spanish, & &1["id"]) == @prayer_ids

      for {es, en} <- Enum.zip(spanish, Content.prayers()) do
        assert Map.delete(es["title"], "es") == en["title"]
        assert Map.delete(es["text"], "es") == en["text"]
      end

      for {es, en} <- Enum.zip(spanish, Content.prayers()) do
        assert es["title"]["es"] != en["title"]["en"], "#{es["id"]} has no Spanish title"
        assert es["text"]["es"] != en["text"]["en"], "#{es["id"]} has no Spanish text"

        assert Enum.all?(es["text"]["es"], &(is_binary(&1) and String.trim(&1) != "")),
               "#{es["id"]} has a blank Spanish line"
      end
    end

    test "the Spanish document has a version and a date of its own" do
      refute Content.version(Content.document("es")) == Content.version()
      spanish_files_at = Enum.map(Content.spanish_files(), & &1.updated_at)

      assert Content.updated_at("es") ==
               Enum.max([Content.updated_at() | spanish_files_at], DateTime)
    end

    test "the quotes in Spanish: every quote, same order, author and source" do
      english = Content.quotes()
      spanish = Content.quotes("es")

      assert spanish["rotation"] == english["rotation"]
      assert length(spanish["items"]) == length(english["items"])

      for {es, en} <- Enum.zip(spanish["items"], english["items"]) do
        refute es["author"] == "", en["author"]
        # A cited work gets its Spanish title; an uncited quote stays uncited.
        assert is_nil(es["source"]) == is_nil(en["source"]), en["author"]
        refute es["text"] == en["text"], "#{en["author"]}: no Spanish text"
        assert Map.get(es, "ai_translated", true) == true
      end

      assert Content.quotes("en") == english

      assert Enum.at(spanish["items"], 8)["author"] == "San Luis María Grignion de Montfort"
      assert Enum.at(english["items"], 8)["author"] == "St. Louis de Montfort"
    end

    test "the spoken Rosary records no Spanish: its prayer clips say the English" do
      spanish_words =
        for p <- Content.prayers("es"), line <- p["text"]["es"], do: line

      for clip <- PrayerAudio.clips([:prayer]) do
        refute Enum.any?(spanish_words, &String.contains?(clip.text, &1)), "#{clip.name}"
      end
    end
  end

  describe "version/1" do
    test "is short, and the same every time for the same content" do
      assert Content.version() =~ ~r/^[0-9a-f]{16}$/
      assert Content.version() == Content.version()
      assert Content.version(Content.document()) == Content.version()
    end

    test "changes when one word of one prayer changes" do
      document =
        update_in(
          Content.document(),
          ["prayers", Access.at(3), "text", "en", Access.at(0)],
          fn line ->
            String.replace(line, "full of grace", "full of graces")
          end
        )

      assert get_in(document, ["prayers", Access.at(3), "id"]) == "hail_mary"
      refute Content.version(document) == Content.version()
    end

    test "changes when a line is broken differently, even with the same words" do
      document =
        update_in(Content.document(), ["prayers", Access.at(4), "text", "en"], fn [a, b, c] ->
          [a <> " " <> b, c]
        end)

      refute Content.version(document) == Content.version()
    end

    test "changes when the prayers are reordered" do
      document = update_in(Content.document(), ["prayers"], &Enum.reverse/1)

      refute Content.version(document) == Content.version()
    end
  end
end
