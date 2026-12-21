defmodule LumenViae.Rosary.PrayerBook.SpanishTest do
  @moduledoc """
  The Prayer Book's Spanish (`priv/library/es/prayer_book.json` and the
  Rosary's Spanish the book reuses): pinned, in the book's order, and never
  a second copy of a Rosary prayer.
  """
  use ExUnit.Case, async: true

  alias LumenViae.Rosary.Content
  alias LumenViae.Rosary.Library
  alias LumenViae.Rosary.PrayerBook.Spanish

  # Change the file: bump its updated_at and set the new pair here. Every
  # text's source, or its marking as the team's translation, is listed in
  # priv/library/es/SOURCES.md.
  @pinned {~U[2026-12-21 23:45:00Z], "472d9f0b0f72cea8"}

  # The team's own translations, marked for the app's notice
  # (priv/library/es/SOURCES.md, the third list), plus the Seven Sorrows
  # closing prayer the Rosary marks, and St. Bridget's (its rubrics are the
  # team's; its verses Torres Amat's). The St Andrew and Sacred Heart
  # (efficacious) novenas left it on 14 Nov 2026 (orch-lead): St Andrew is
  # the Archdiocese of Philadelphia's Spanish, the Sacred Heart
  # sanpiodapietrelcina.org's. St Therese's novena joined it the same day
  # (the whole novena is the team's); St Jude's twin left it on 15 Nov 2026,
  # since only its invocation (marked as a part) is the team's. So did the Holy Spirit and St Joseph novenas, the team's
  # throughout (no published Spanish of either was found).
  @ai_translated_count 88

  # A prayer newly added in English, until the Spanish team adds it to
  # priv/library/es/prayer_book.json.
  @awaiting_spanish ~w()

  # Abraham, 10 Nov 2026: "Follow how other apps do it". The prayer is
  # "Ave María", and counted "Ave Marías", never "Avemaría".
  test "the Hail Mary is written Ave María, and counted Ave Marías" do
    for prayer <- Spanish.prayers(), field <- [prayer.title, prayer.text] do
      for text <- List.wrap(field), is_binary(text) do
        refute text =~ ~r/avemar/i, "#{prayer.id}: #{text}"
      end
    end
  end

  test "the file is pinned by its date and words" do
    assert {Spanish.file_updated_at(), Spanish.file_version()} == @pinned, """
    priv/library/es/prayer_book.json changed (now #{DateTime.to_iso8601(Spanish.file_updated_at())}, #{Spanish.file_version()}).
    Bump its updated_at and set @pinned to the new pair.
    """
  end

  test "every translation is a prayer the book prints, in the book's order" do
    book_ids = Enum.map(Library.served(:prayer_book, "prayers"), & &1.id)
    ids = Enum.map(Spanish.prayers(), & &1.id)

    assert ids == Enum.filter(book_ids, &(&1 in ids))
    # Every prayer the book prints has Spanish, but the ones still waiting
    # for it, which read in English until the Spanish team adds them.
    assert ids == book_ids -- @awaiting_spanish
    assert Enum.all?(@awaiting_spanish, &(&1 in book_ids))
  end

  test "the team's translations are marked" do
    assert Enum.count(Spanish.prayers(), &Map.get(&1, :ai_translated)) == @ai_translated_count
  end

  test "each one has a title and words, and only the keys a client reads" do
    for prayer <- Spanish.prayers() do
      assert is_binary(prayer.title) and prayer.title != "", prayer.id
      assert is_binary(prayer.text) and prayer.text != "", prayer.id

      assert Enum.sort(Map.keys(prayer) -- [:ai_translated, :origin, :foot_credit, :short_credit]) ==
               [
                 :id,
                 :text,
                 :title
               ]

      assert Map.get(prayer, :ai_translated, true) == true
    end
  end

  test "a Rosary prayer the book prints is the Rosary's own Spanish" do
    rosary = Map.new(Content.prayers("es"), &{&1["id"], &1})
    book_ids = Enum.map(Library.served(:prayer_book, "prayers"), & &1.id)
    reused = for p <- Spanish.prayers(), p.id in Content.prayer_ids(), do: p

    assert reused != []

    for prayer <- reused do
      assert prayer.id in book_ids
      assert prayer.title == rosary[prayer.id]["title"]["es"]
      assert prayer.text == Enum.join(rosary[prayer.id]["text"]["es"], "\n")
    end

    # A Rosary prayer still in English (no official Spanish) is left out.
    for {id, prayer} <- rosary, prayer["text"]["es"] == prayer["text"]["en"] do
      refute id in Enum.map(reused, & &1.id)
    end
  end

  test "the Spanish date is never earlier than either source" do
    refute DateTime.compare(Spanish.updated_at(), Spanish.file_updated_at()) == :lt
    refute DateTime.compare(Spanish.updated_at(), Content.updated_at("es")) == :lt
  end

  # novenas-api-nine (orch-lead, 14 Nov 2026): each novena's Spanish is a
  # published text, and each part stands in its twin. The exceptions are
  # marked ai_translated: the Immaculate Conception's versicles and collects
  # (the team's Spanish from the Latin; Abraham, 10 Nov 2026, Q1 "A"), St
  # Jude's invocation (no published Spanish), and all of St Therese, the
  # Holy Spirit and St Joseph (none found).
  test "the new novenas' Spanish: published texts, by part, in their twins" do
    by_id = Map.new(Spanish.novenas(), &{&1.id, &1})

    assert Map.keys(by_id) |> Enum.sort() ==
             ~w(holy_spirit immaculate_conception our_lady_of_guadalupe our_mother_of_perpetual_help sacred_heart st_andrew_christmas st_joseph st_jude st_therese)

    novenas = Map.new(Library.served(:prayer_book, "novenas"), &{&1.id, &1})
    twins = Map.new(Spanish.prayers(), &{&1.id, &1})

    team_parts =
      ~w(immaculate_conception_tota_pulchra immaculate_conception_closing st_jude_novena_invocation)

    for {id, spanish} <- by_id do
      team? = id in ~w(holy_spirit st_joseph st_therese)
      assert spanish.ai_translated == team?, id

      assert Enum.filter(spanish.parts, & &1.ai_translated) |> Enum.map(& &1.id) ==
               Enum.filter(Enum.map(spanish.parts, & &1.id), &(team? or &1 in team_parts)),
             id

      assert length(spanish.day_titles) == novenas[id].length, id

      own =
        for day <- novenas[id].days,
            part <- day.parts,
            is_binary(part.id),
            uniq: true,
            do: part.id

      assert Enum.map(spanish.parts, & &1.id) == own, id

      twin = twins[novenas[id].prayer_id]
      assert Enum.all?(spanish.parts, &String.contains?(twin.text, &1.text)), id
    end

    assert length(by_id["st_andrew_christmas"].day_titles) == 25

    [andrew] = by_id["st_andrew_christmas"].parts
    assert andrew.text =~ "dígnate, te suplico, oh Dios mío"
    refute Map.has_key?(twins["st_andrew_novena"], :ai_translated)

    ic = Map.new(by_id["immaculate_conception"].parts, &{&1.id, &1.text})
    assert ic["immaculate_conception_tota_pulchra"] =~ "℣. Toda hermosa eres, oh María."

    assert ic["immaculate_conception_closing"] =~
             "Oh Dios, que por la Inmaculada Concepción de la Virgen"

    assert ic["immaculate_conception_d1"] =~ "Aquí me tenéis a vuestros santísimos pies"
  end

  test "a novena's prayer says where it comes from in Spanish, as its novena does" do
    prayers = Map.new(Spanish.prayers(), &{&1.id, &1})

    assert prayers["our_lady_of_guadalupe_novena"].origin ==
             "Novena del R. P. Fr. José Francisco Valdés, religioso de la Provincia de San Diego de México · según el Manualito de piadosas devociones (México, 1872) y EWTN Español"

    assert prayers["memorare"].origin ==
             "Atribuida a san Bernardo de Claraval, siglo XII · según el Compendio del Catecismo de la Iglesia Católica"
  end

  test "every Rosary prayer the book serves in Spanish says where it comes from, its words untouched" do
    rosary = Map.new(Content.prayers("es"), &{&1["id"], &1})

    for prayer <- Spanish.prayers(), Map.has_key?(rosary, prayer.id) do
      assert is_binary(prayer[:origin]), prayer.id
      assert prayer.text == Enum.join(rosary[prayer.id]["text"]["es"], "\n")
    end
  end

  test "every chapter has its Spanish name, topic and section titles, in the book's order" do
    book = Library.served(:prayer_book, "chapters")
    spanish = Spanish.chapters()

    assert Enum.map(spanish, & &1.id) == Enum.map(book, & &1.id)

    for {chapter, es} <- Enum.zip(book, spanish) do
      assert length(es.section_titles) == length(chapter.sections), chapter.id
      assert is_nil(es.note) == is_nil(chapter.note), chapter.id
      refute es.title == chapter.title and es.topic == chapter.topic, chapter.id
    end

    assert %{title: "La Santísima Virgen", topic: "Oraciones a María"} =
             Enum.find(spanish, &(&1.id == "our_lady"))
  end

  # The app shows "Traducción hecha con inteligencia artificial." under an
  # ai_translated text, so its source line names only the source (Abraham,
  # 10 Nov, Action Desk "A"; product-pm, 23 Nov).
  test "an ai_translated text's credits name its source, not the team as translator" do
    for prayer <- Spanish.prayers(), Map.get(prayer, :ai_translated) do
      for key <- [:origin, :foot_credit, :short_credit], text = Map.get(prayer, key), text do
        refute text =~ ~r/traducci[oó]n del equipo|traducid[oa]s? del lat[ií]n por el equipo/u,
               "#{prayer.id} #{key}: #{text}"
      end
    end
  end

  test "a Spanish short credit names the author, shorter than the origin" do
    for prayer <- Spanish.prayers(), Map.has_key?(prayer, :short_credit) do
      assert String.length(prayer.short_credit) < String.length(prayer.origin), prayer.id
    end

    spanish = Map.new(Spanish.prayers(), &{&1.id, &1})

    assert spanish["holy_spirit_novena"].short_credit ==
             "Los Padres del Espíritu Santo · 1947"

    for id <- ~w(st_jude_novena st_andrew_novena peace_prayer immaculate_conception_novena) do
      refute Map.has_key?(spanish[id], :short_credit), id
    end

    assert %{
             short_credit: "P. Lawrence G. Lovasik, S.V.D. · según la publica EWTN"
           } =
             Enum.find(Spanish.prayers(), &(&1.id == "st_joseph_novena"))

    refute Map.has_key?(spanish["memorare"], :short_credit)
  end

  # design, 17 Nov 2026: the foot credits whoever the Spanish wording comes
  # from. The whole origin where the English one is a credit; else only the
  # book, publisher or shrine ("Según ..."), never the tradition and
  # century; nothing for the team's own translation.
  test "a Spanish foot shows only a credit owed" do
    english = Map.new(LumenViae.Rosary.Library.served(:prayer_book, "prayers"), &{&1.id, &1})
    spanish = Map.new(Spanish.prayers(), &{&1.id, &1})

    for {id, prayer} <- spanish, Map.has_key?(prayer, :origin) do
      cond do
        english[id].origin_credit ->
          assert prayer.foot_credit == prayer.origin, id

        # Desclée De Brouwer's permission (15 Dec 2026) asks for its own words.
        prayer.origin =~ " · Citas extraídas " ->
          assert prayer.foot_credit =~ ~r/^Citas extraídas /, id

        prayer.origin =~ " · según " ->
          assert prayer.foot_credit =~ ~r/^Según /, id

        true ->
          refute Map.has_key?(prayer, :foot_credit), id
      end
    end

    assert spanish["angelus"].foot_credit ==
             "Según el Compendio del Catecismo de la Iglesia Católica"

    assert spanish["confiteor"].foot_credit ==
             "Citas extraídas del «Misal diario y vesperal» de Dom Gaspar Lefebvre, en la traducción del P. Germán Prado. Desclée De Brouwer, Bilbao, España 1962"

    assert spanish["hail_mary"].foot_credit ==
             "Según el Compendio del Catecismo de la Iglesia Católica"

    assert spanish["memorare"].foot_credit == spanish["memorare"].origin
    refute Map.has_key?(spanish["ave_maris_stella"], :foot_credit)
  end

  # design, 16 Nov 2026: the two languages of one prayer match. A Spanish
  # credit stands under the title only where the English one does.
  test "a Spanish short credit only where the English twin has one" do
    english =
      Map.new(LumenViae.Rosary.Library.sections(:prayer_book)["prayers"], &{&1["id"], &1})

    for prayer <- Spanish.prayers(), Map.has_key?(prayer, :short_credit), english[prayer.id] do
      assert english[prayer.id]["short_credit"], "#{prayer.id} is credited in Spanish only"
    end
  end
end
