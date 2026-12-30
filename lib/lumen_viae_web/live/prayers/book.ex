defmodule LumenViaeWeb.Live.Prayers.Book do
  @moduledoc """
  The Prayer Book as the Prayers pages read it, as the iOS app's
  `PrayerBook` (and the Android app's `PrayerBookIndex`) reads it: prayers
  by id, the chapter a prayer belongs to, the search, the lists the
  Prayers page opens on and the painting each card shows.

  Presentation only. The words are the domain's
  (`LumenViae.Rosary.get_prayer_book!/1`); how the apps arrange them, which
  prayers open the page and which paintings hang beside them, is the
  apps', and this is the website's copy of it. It never queries beyond
  `load/1`.
  """

  alias LumenViae.LiturgicalCalendar
  alias LumenViae.Rosary
  alias LumenViaeWeb.Components.MysteryPainting
  alias LumenViaeWeb.PaintingLibrary

  defstruct chapters: [], prayers: %{}, antiphons: [], orders: [], novenas: %{}

  @type t :: %__MODULE__{
          chapters: [map()],
          prayers: %{String.t() => map()},
          antiphons: [map()],
          orders: [map()],
          novenas: %{String.t() => map()}
        }

  # The first prayers, a row each under Everyday Prayers.
  @everyday_ids ~w(our_father hail_mary glory_be apostles_creed)

  # Her best-known prayers, on the shelf after the season's song to Mary.
  @best_known_marian_ids ~w(hail_mary memorare litany_loreto)

  # The prayers that go by their Latin name, whose Latin is set beneath
  # (or, on a prayer's page, above) the English title
  # (PrayerBook.latinNamesKnown). Any other Latin title only translates the
  # English one and is not drawn.
  @latin_names_known MapSet.new(~w(
    our_father hail_mary glory_be hail_holy_queen
    angele_dei visita_quaesumus in_manus_tuas nunc_dimittis benedictus
    magnificat te_deum confiteor requiem_aeternam de_profundis
    beati_quorum miserere domine_non_sum_dignus anima_christi suscipe
    adoro_te o_sacrum_convivium ave_verum o_salutaris tantum_ergo
    veni_creator veni_sancte_spiritus sub_tuum ave_maris_stella
    alma_redemptoris ave_regina_caelorum regina_caeli inviolata salve_mater
    tota_pulchra flos_carmeli stabat_mater totus_tuus ad_te_beate_ioseph
    actiones_nostras da_pacem
  ))

  # Prayers printed in more than one topic whose home is not the first of
  # them (PrayerBook.homes): without these the Hail, Holy Queen would be
  # headed Holy Mass and Communion.
  @homes %{
    "angele_dei" => "saints",
    "angelus" => "our_lady",
    "regina_caeli" => "our_lady",
    "miraculous_medal" => "our_lady",
    "mary_after_communion" => "our_lady",
    "hail_holy_queen" => "our_lady",
    "requiem_aeternam" => "departed",
    "st_gertrude" => "departed",
    "come_holy_ghost" => "holy_ghost",
    "spiritual_communion" => "sacrament",
    "anima_christi" => "our_lord",
    "en_ego" => "our_lord",
    "suscipe" => "our_lord",
    "st_michael_prayer" => "saints",
    "st_patrick_breastplate" => "saints",
    "st_francis_before_crucifix" => "saints",
    "rosary_closing_prayer" => "church",
    "te_deum" => "thanks"
  }

  # The five parts of the book the topics are gathered into, each a shelf
  # under All Topics (PrayerBookPart, and each chapter's part in
  # PrayerBook's layouts). A topic not named here stands in the last.
  @parts [
    {"Every Day", ~w(first day short)},
    {"The Sacraments", ~w(mass penance sacrament)},
    {"God, Our Lady and the Saints", ~w(holy_ghost our_lord our_lady st_joseph saints)},
    {"Through the Year", ~w(seasons thanks litanies)},
    {"For Others, and in Need", ~w(church sick departed needs)}
  ]

  @first_chapter "first"
  @novenas_chapter "novenas"
  @our_lady_chapter "our_lady"

  @search_stop ~w(a an and of the to o for in on at)
  @topic_stop ~w(a an and at for in of on the to with pray prayer prayers)

  @doc """
  The whole book, read through the domain as `actor`; with
  `novenas: true`, its novenas too.
  """
  def load(actor, opts \\ []) do
    novenas = if Keyword.get(opts, :novenas, false), do: [:novenas], else: []

    Rosary.get_prayer_book!(
      actor: actor,
      load: [:chapters, :prayers, :marian_antiphons, :orders] ++ novenas
    )
    |> new()
  end

  @doc "The index over a book the domain served; its orders of prayer and novenas when loaded."
  def new(%{chapters: chapters, prayers: prayers, marian_antiphons: antiphons} = book) do
    %__MODULE__{
      chapters: chapters,
      prayers: Map.new(prayers, &{&1.id, &1}),
      antiphons: antiphons,
      orders: if(is_list(Map.get(book, :orders)), do: book.orders, else: []),
      novenas: novenas_by_twin(Map.get(book, :novenas))
    }
  end

  defp novenas_by_twin(novenas) when is_list(novenas), do: Map.new(novenas, &{&1.prayer_id, &1})
  defp novenas_by_twin(_not_loaded), do: %{}

  def everyday_ids, do: @everyday_ids

  @doc "The Novenas topic's id: `/prayers/topics/novenas`."
  def novenas_chapter_id, do: @novenas_chapter
  def first_chapter_id, do: @first_chapter
  def our_lady_chapter_id, do: @our_lady_chapter

  @doc "A prayer's page."
  def prayer_path(id), do: "/prayers/#{id}"

  @doc "A chapter's page."
  def chapter_path(id), do: "/prayers/topics/#{id}"

  @doc "\"1 prayer\", \"5 prayers\"."
  def count_label(1), do: "1 prayer"
  def count_label(n), do: "#{n} prayers"

  @doc "How many prayers the book prints."
  def prayer_count(%__MODULE__{prayers: prayers}), do: map_size(prayers)

  def prayer(%__MODULE__{prayers: prayers}, id), do: Map.get(prayers, id)

  @doc "The novena whose twin is this prayer, when the book was loaded with its novenas."
  def novena(%__MODULE__{novenas: novenas}, prayer_id), do: Map.get(novenas, prayer_id)

  def chapter(%__MODULE__{} = book, @novenas_chapter), do: novenas_chapter(book)
  def chapter(%__MODULE__{chapters: chapters}, id), do: Enum.find(chapters, &(&1.id == id))

  @doc "The prayers with these ids, in order; an id the book does not carry is skipped."
  def prayers(%__MODULE__{prayers: prayers}, ids),
    do: ids |> Enum.map(&prayers[&1]) |> Enum.reject(&is_nil/1)

  @doc """
  The prayer's home topic: the one `PrayerBook.homes` names for it, where
  that topic prints it, else the first topic that does.
  """
  def home_chapter(%__MODULE__{novenas: novenas} = book, prayer_id)
      when is_map_key(novenas, prayer_id),
      do: novenas_chapter(book)

  def home_chapter(book, prayer_id), do: book_home_chapter(book, prayer_id)

  defp book_home_chapter(%__MODULE__{chapters: chapters} = book, prayer_id) do
    named = @homes[prayer_id] && chapter(book, @homes[prayer_id])

    if named && prayer_id in named.prayer_ids,
      do: named,
      else: Enum.find(chapters, &(prayer_id in &1.prayer_ids))
  end

  @doc """
  The book's five parts, each `%{title:, chapters:}` with its topics in
  the book's order, as All Topics shelves them.
  """
  def parts(%__MODULE__{chapters: chapters} = book) do
    named = @parts |> Enum.flat_map(&elem(&1, 1)) |> MapSet.new()
    last = length(@parts) - 1
    novenas = List.wrap(novenas_chapter(book))

    @parts
    |> Enum.with_index()
    |> Enum.map(fn {{title, ids}, i} ->
      shelf = Enum.filter(chapters, &(&1.id in ids or (i == last and &1.id not in named)))

      %{
        title: title,
        chapters: if(title == "Through the Year", do: shelf ++ novenas, else: shelf)
      }
    end)
  end

  ## Novenas

  @doc """
  The Novenas topic (`/prayers/topics/novenas`): the website's own, as the
  app's Novenas card, holding every novena's twin prayer by title. Shaped
  like a chapter, so the topic page, All Topics and search take it as one.
  Nil when the book was loaded without its novenas.
  """
  def novenas_chapter(%__MODULE__{novenas: novenas}) when novenas == %{}, do: nil

  def novenas_chapter(%__MODULE__{novenas: novenas}) do
    ids =
      novenas |> Map.values() |> Enum.sort_by(&sort_title(&1.title)) |> Enum.map(& &1.prayer_id)

    %{
      id: @novenas_chapter,
      numeral: nil,
      title: "Novenas",
      latin_title: "Novenæ",
      topic: "Novenas",
      note: "Nine days of prayer, prayed one day at a time.",
      search_words: ["novena", "novenas", "nine days"],
      prayer_ids: ids,
      sections: [%{title: "Novenas", prayer_ids: ids}]
    }
  end

  @doc """
  The Prayers page's Novenas shelf on `date`, each `%{prayer:, title:,
  note:, painting:}`: a novena whose days are under way first (its first
  day reached, its feast not), then the rest by their next feast, then
  those for any time. The note is the feast's date, "Now, to" the last
  day while it is under way, or "Any time".
  """
  def novena_shelf(%__MODULE__{novenas: novenas} = book, %Date{} = date) do
    novenas
    |> Map.values()
    |> Enum.map(fn novena ->
      feast = next_feast(novena.feast, date)

      under_way? =
        feast != nil and Date.compare(date, Date.add(feast, -novena.length)) != :lt and
          Date.compare(date, feast) == :lt

      %{
        prayer: prayer(book, novena.prayer_id),
        title: novena.list_title || novena.title,
        note: novena_note(feast, under_way?),
        painting: novena_painting(book, novena),
        order:
          {if(under_way?, do: 0, else: if(feast, do: 1, else: 2)),
           feast && Date.to_gregorian_days(feast), sort_title(novena.title)}
      }
    end)
    |> Enum.reject(&is_nil(&1.prayer))
    |> Enum.sort_by(& &1.order)
    |> Enum.map(&Map.delete(&1, :order))
  end

  @doc "A novena's feast on or after `date`, or nil for a novena of any time."
  def next_feast(%{kind: "fixed", month: month, day: day}, %Date{year: year} = date) do
    this_year = Date.new!(year, month, day)
    if Date.compare(this_year, date) == :lt, do: Date.new!(year + 1, month, day), else: this_year
  end

  def next_feast(%{kind: "easter", days_from_easter: days}, %Date{year: year} = date) do
    this_year = Date.add(LiturgicalCalendar.easter(year), days)

    if Date.compare(this_year, date) == :lt,
      do: Date.add(LiturgicalCalendar.easter(year + 1), days),
      else: this_year
  end

  def next_feast(_none, _date), do: nil

  defp novena_note(nil, _under_way?), do: "Any time"
  defp novena_note(feast, true), do: "Now, to " <> month_day(Date.add(feast, -1))
  defp novena_note(feast, _not_yet), do: month_day(feast)

  defp month_day(date), do: Calendar.strftime(date, "%B ") <> Integer.to_string(date.day)

  defp novena_painting(book, novena), do: prayer_painting(book, novena.prayer_id)

  defp sort_title(title), do: title |> String.replace_prefix("The ", "") |> String.downcase()

  @doc "The chapters either side of this one, each nil at an end."
  def neighbours(list, item) do
    case Enum.find_index(list, &(&1 == item)) do
      nil -> {nil, nil}
      0 -> {nil, Enum.at(list, 1)}
      i -> {Enum.at(list, i - 1), Enum.at(list, i + 1)}
    end
  end

  @doc "The prayer's name in a list, as most people say it (\"Hail Mary\")."
  def list_name(%{list_title: list_title, title: title}), do: list_title || title

  @doc """
  The prayer's second name (BookPrayer.secondTitle): its English for the
  one titled in Latin ("Memorare"), else its Latin only where the prayer
  goes by that name (`PrayerBook.latinNamesKnown`), never the name said
  twice. Everywhere else, nil.
  """
  def second_title(%{english_name: english}) when is_binary(english), do: english

  def second_title(%{id: id, latin_title: latin, title: title}) when is_binary(latin) do
    if MapSet.member?(@latin_names_known, id) and not same_name?(latin, title),
      do: latin,
      else: nil
  end

  def second_title(_prayer), do: nil

  @doc """
  Where the prayer comes from, as the page shows it: `{under_title, at_foot}`.
  Under the title only the prayer's `short_credit`, which the book carries
  only when it names the author (design, 16 Nov 2026). At the foot the
  origin, only where it is a credit owed (`origin_credit`: an author, a book,
  a publisher); one that is only a tradition and a century ("Western Church
  · 13th–16th century") shows nowhere on the page (Abraham, 17 Nov 2026).
  The Sources page still lists every origin.
  """
  def origin_lines(%{origin: origin} = prayer) when is_binary(origin) and origin != "",
    do: {Map.get(prayer, :short_credit), if(Map.get(prayer, :origin_credit) == true, do: origin)}

  def origin_lines(_prayer), do: {nil, nil}

  @doc "Whether the second name is the Latin one, for its `lang`."
  def second_title_latin?(%{english_name: english}), do: not is_binary(english)

  ## The season's song to Mary

  @doc """
  The visitor's date from the offset the `UserTimezone` hook sends
  (minutes, positive west of UTC, as `Date.getTimezoneOffset()`), or
  `:error` for anything that is not one. Before it comes, the pages use
  the server's date.
  """
  def local_date(offset) when is_integer(offset) and abs(offset) <= 24 * 60 do
    {:ok, DateTime.utc_now() |> DateTime.add(-offset * 60, :second) |> DateTime.to_date()}
  end

  def local_date(_offset), do: :error

  @doc "The song to Mary the Church sings on `date`, from the book's `marian_antiphons`."
  def antiphon(%__MODULE__{antiphons: antiphons}, %Date{} = date) do
    begins = date |> LiturgicalCalendar.marian_antiphon_season() |> Atom.to_string()
    Enum.find(antiphons, &(&1.begins == begins))
  end

  @doc """
  The Prayers to Mary shelf: the season's song first, then her best-known
  prayers, leaving out the song and any already under Everyday Prayers.
  Each `%{prayer:, note:, painting:, seasonal?:}`.
  """
  def marian_shelf(%__MODULE__{} = book, %Date{} = date) do
    antiphon = antiphon(book, date)
    seasonal_id = antiphon && antiphon.prayer_id

    seasonal =
      case seasonal_id && prayer(book, seasonal_id) do
        nil ->
          []

        prayer ->
          [
            %{
              prayer: prayer,
              note: "This season",
              painting: antiphon_painting(antiphon.begins),
              seasonal?: true
            }
          ]
      end

    known =
      for id <- @best_known_marian_ids,
          id != seasonal_id,
          id not in @everyday_ids,
          prayer = prayer(book, id) do
        %{
          prayer: prayer,
          note: prayer.english_name,
          painting: prayer_painting(book, id),
          seasonal?: false
        }
      end

    seasonal ++ known
  end

  ## Advent

  @doc """
  The Advent prayers to bring forward on `date`, each `%{prayer:, note:,
  painting:, path:}`: the wreath collects from the eve of the First Sunday
  of Advent to 24 December, and from 17 to 23 December the O Antiphons
  before them. Each opens at today's heading (`#today`), carrying the
  visitor's date (`?on=`, `page_date/2`). Empty outside Advent.
  """
  def advent_cards(%__MODULE__{} = book, %Date{} = date) do
    ids =
      cond do
        not advent_window?(date) -> []
        o_antiphon_day?(date) -> ~w(o_antiphons advent_wreath_collects)
        true -> ~w(advent_wreath_collects)
      end

    for id <- ids, prayer = prayer(book, id), mark = season_mark(id, date) do
      %{
        prayer: prayer,
        note: season_note(prayer, mark),
        painting: prayer_painting(book, id),
        path: prayer_path(id) <> "?on=#{Date.to_iso8601(date)}#today"
      }
    end
  end

  # The line under a prayer on the Advent card (the apps' shelfNote): the
  # O Antiphons' antiphon of the day by its own opening words, up to the
  # first comma ("O Wisdom"), since its heading only repeats the date; else
  # the part's heading without its stop.
  defp season_note(%{id: "o_antiphons", english: english}, mark) when is_binary(english) do
    paragraphs =
      english |> String.split(~r/\n\s*\n/) |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

    with at when is_integer(at) <- Enum.find_index(paragraphs, &(&1 == "[" <> mark <> "]")),
         line when is_binary(line) <- Enum.at(paragraphs, at + 1),
         [opening, _ | _] <- line |> String.split("\n") |> hd() |> String.split(","),
         opening when opening != "" <- String.trim(opening) do
      opening
    else
      _ -> String.trim_trailing(mark, ".")
    end
  end

  defp season_note(_prayer, mark), do: String.trim_trailing(mark, ".")

  @doc """
  The heading of a prayer's part for `date`, as its text prints it
  ("December 21.", "The Second Sunday of Advent."), for the prayer page to
  mark Today; nil for a prayer with no such parts or a day outside them.
  The wreath's week runs from its Sunday's eve, so Saturday evening's
  candle is the next Sunday's.
  """
  def season_mark("o_antiphons", %Date{} = date) do
    if o_antiphon_day?(date), do: "December #{date.day}."
  end

  def season_mark("advent_wreath_collects", %Date{} = date) do
    if advent_window?(date) do
      sunday = LiturgicalCalendar.advent_start(date.year)
      week = min(div(Date.diff(date, sunday) + 1, 7) + 1, 4)
      "The #{Enum.at(~w(First Second Third Fourth), week - 1)} Sunday of Advent."
    end
  end

  def season_mark(_prayer_id, _date), do: nil

  defp advent_window?(%Date{year: year} = date) do
    eve = Date.add(LiturgicalCalendar.advent_start(year), -1)
    Date.compare(date, eve) != :lt and Date.compare(date, Date.new!(year, 12, 24)) != :gt
  end

  defp o_antiphon_day?(%Date{month: 12, day: day}), do: day in 17..23
  defp o_antiphon_day?(_date), do: false

  @doc """
  The day a page is drawn for: the server's (UTC) date, or the visitor's
  own date when a link carries it as `?on=` (the Prayers page passes its
  local date), believed only within a day of the server's. Where the
  `:any_page_date?` setting is on (development), any date is believed, so
  a season can be looked at out of season.
  """
  def page_date(param, %Date{} = server_today) do
    with true <- is_binary(param),
         {:ok, date} <- Date.from_iso8601(param),
         true <-
           Application.get_env(:lumen_viae, :any_page_date?, false) or
             abs(Date.diff(date, server_today)) <= 1 do
      date
    else
      _ -> server_today
    end
  end

  ## Paintings (PrayerBookPaintings.swift)

  # Every painting is `{name, focal x, focal y}`: the iOS asset and where
  # its subject sits, served from priv/static/images/paintings as the app
  # bundles it. A scene the website lacks hangs its topic's painting, as
  # iOS hangs a topic's painting on a prayer with no scene of its own.

  # A topic's painting, on its card in All Topics and at the head of its page.
  @topics %{
    "first" => {"topic_first_prayers", 0.5, 0.3},
    "day" => {"topic_daily_prayers", 0.5, 0.45},
    "short" => {"topic_short_prayers", 0.5, 0.3},
    "mass" => {"topic_holy_mass", 0.5, 0.5},
    "penance" => {"topic_confession", 0.5, 0.35},
    "sacrament" => {"topic_blessed_sacrament", 0.5, 0.45},
    "holy_ghost" => {"topic_holy_trinity", 0.5, 0.2},
    "our_lord" => {"topic_our_lord", 0.5, 0.25},
    "our_lady" => {"season_advent", 0.5, 0.25},
    "st_joseph" => {"devotion_st_joseph", 0.5, 0.2},
    "saints" => {"devotion_guardian_angels", 0.5, 0.3},
    "seasons" => {"topic_feasts_seasons", 0.5, 0.4},
    "novenas" => {"mary_immaculate_conception", 0.5, 0.3},
    "thanks" => {"topic_thanksgiving", 0.5, 0.3},
    "litanies" => {"feast_all_saints", 0.5, 0.3},
    "church" => {"topic_for_the_living", 0.5, 0.6},
    "sick" => {"topic_sick_dying", 0.5, 0.55},
    "departed" => {"devotion_holy_souls", 0.5, 0.4},
    "needs" => {"topic_needs", 0.5, 0.35}
  }

  # Where a topic's painting sits, top to bottom, at the head of its page on
  # a wide screen. The band there is three times as wide as it is tall, and
  # the app's focal point, set for a phone's upright crop, leaves these
  # seven without a face.
  @wide_topic_focus %{
    "day" => 0.12,
    "our_lady" => 0.12,
    "st_joseph" => 0.28,
    "saints" => 0.16,
    "short" => 0.1,
    "thanks" => 0.08,
    "departed" => 0.16
  }

  # Over a prayer with no topic, as iOS hangs Our Lady at prayer.
  @saved {"glorious_assumption", 0.5, 0.3}

  # Each prayer's scene (PrayerBookPainting.scenes), as iOS names them.
  @scenes (
            trinity = {"devotion_holy_trinity", 0.5, 0.3}
            nicene = {"topic_holy_trinity", 0.5, 0.2}
            pentecost = {"glorious_pentecost", 0.5, 0.3}
            rosary = {"feast_our_lady_of_the_rosary", 0.5, 0.3}
            prodigal = {"topic_confession", 0.5, 0.35}
            immaculate = {"mary_immaculate_conception", 0.5, 0.25}
            at_prayer = {"mary_virgin_in_prayer", 0.5, 0.35}
            mercy = {"mary_mother_of_mercy", 0.5, 0.3}
            carmel = {"mary_mount_carmel", 0.5, 0.25}
            sorrows = {"mary_mater_dolorosa", 0.45, 0.35}
            holy_name = {"jesus_holy_name", 0.5, 0.2}
            sacred_heart = {"topic_our_lord", 0.5, 0.25}
            blood = {"jesus_precious_blood", 0.5, 0.35}
            host = {"jesus_eucharist_saviour", 0.5, 0.3}
            joseph = {"devotion_st_joseph", 0.5, 0.2}
            carpenter = {"saint_joseph_carpenter", 0.5, 0.4}
            happy_death = {"topic_sick_dying", 0.5, 0.55}
            family = {"prayer_holy_family", 0.6, 0.4}
            aquinas = {"saint_thomas_aquinas", 0.5, 0.3}
            david = {"psalm_king_david", 0.5, 0.25}
            night = {"hour_night", 0.5, 0.4}
            blind = {"jesus_healing_blind", 0.5, 0.4}
            angel = {"devotion_guardian_angels", 0.5, 0.3}
            baptism = {"luminous_baptism", 0.5, 0.3}
            teresa = {"saint_teresa_purgatory", 0.5, 0.35}
            mond = {"crucifixion_mond", 0.5, 0.3}
            francis = {"saint_francis_desert", 0.6, 0.6}
            ignatius = {"saint_ignatius", 0.5, 0.3}
            emmaus = {"prayer_supper_emmaus", 0.5, 0.35}
            healing = {"prayer_healing_sick", 0.45, 0.4}
            all_saints = {"feast_all_saints", 0.5, 0.3}
            annunciation = {"joyful_annunciation", 0.5, 0.18}
            good_shepherd = {"jesus_good_shepherd", 0.4, 0.45}
            washing = {"jesus_washing_feet", 0.5, 0.4}
            bernard = {"jesus_anima_christi", 0.5, 0.3}
            crucified = {"sorrowful_crucifixion", 0.5, 0.3}
            visitation = {"joyful_visitation", 0.5, 0.3}
            calvary = {"seven_sorrows_calvary", 0.5, 0.35}
            disputation = {"topic_blessed_sacrament", 0.5, 0.45}
            bolsena = {"topic_holy_mass", 0.5, 0.5}
            last_supper = {"luminous_eucharist", 0.5, 0.35}
            feast_annunciation = {"feast_annunciation", 0.7, 0.5}
            sistine = {"mary_sistine_madonna", 0.5, 0.25}
            maino = {"pentecost_maino", 0.5, 0.3}

            %{
              # The First Prayers
              "sign_of_cross" => trinity,
              "our_father" => {"luminous_proclamation", 0.5, 0.3},
              "hail_mary" => annunciation,
              "glory_be" => trinity,
              "fatima_prayer" => rosary,
              "apostles_creed" => pentecost,
              "nicene_creed" => nicene,
              "act_of_contrition" => prodigal,
              # Daily Prayers
              "morning_offering" => {"hour_morning", 0.5, 0.35},
              "benedictus" => {"saint_john_baptist_birth", 0.65, 0.6},
              "grace_before" => emmaus,
              "grace_after" => last_supper,
              "actiones_nostras" => carpenter,
              "aquinas_before_study" => aquinas,
              "examen" => night,
              "in_manus_tuas" => night,
              "nunc_dimittis" => {"joyful_presentation", 0.5, 0.3},
              "visita_quaesumus" => family,
              # Short Prayers
              "sweet_heart" => sacred_heart,
              "sacred_heart_trust" => good_shepherd,
              "jesus_meek" => washing,
              "my_lord_and_my_god" => {"easter_saint_thomas", 0.4, 0.4},
              "o_sacrament_most_holy" => host,
              "blessed_be_conception" => {"season_advent", 0.5, 0.25},
              "totus_tuus" => at_prayer,
              "st_joseph_pray" => joseph,
              "jmj" => family,
              "jmj_heart_and_soul" => happy_death,
              "holy_spirit_enlighten" => pentecost,
              # Holy Mass and Communion
              "aquinas_before_mass" => aquinas,
              "domine_non_sum_dignus" => host,
              "aquinas_after_mass" => aquinas,
              # Confession
              "miserere" => david,
              "beati_quorum" => david,
              # The Blessed Sacrament
              "adoro_te" => disputation,
              "spiritual_communion" => {"communion_of_apostles", 0.5, 0.5},
              "o_sacrum_convivium" => {"last_supper_juanes", 0.5, 0.35},
              "ave_verum" => {"mass_lamb_of_god", 0.5, 0.3},
              # The Holy Spirit
              "come_holy_ghost" => pentecost,
              "veni_creator" => maino,
              "veni_sancte_spiritus" => pentecost,
              # Our Lord
              "litany_holy_name" => holy_name,
              "jesus_prayer" => blind,
              "golden_arrow" => holy_name,
              "infant_of_prague" => good_shepherd,
              "litany_sacred_heart" => sacred_heart,
              "consecration_sacred_heart" => {"jesus_light_of_the_world", 0.5, 0.3},
              "reparation_sacred_heart" => {"sorrowful_crowning", 0.5, 0.3},
              "efficacious_novena" => sacred_heart,
              "litany_precious_blood" => blood,
              "precious_blood_offering" => mond,
              "en_ego" => crucified,
              "st_bridget_twelve_years" => blood,
              "christ_the_king" => {"feast_christ_the_king", 0.5, 0.3},
              "anima_christi" => bernard,
              # Our Lady
              "hail_holy_queen" => {"glorious_coronation", 0.5, 0.12},
              "litany_loreto" => sistine,
              "alma_redemptoris" => {"joyful_nativity", 0.5, 0.35},
              "ave_regina_caelorum" => {"glorious_assumption", 0.5, 0.3},
              "regina_caeli" => {"easter_appears_to_mary", 0.5, 0.55},
              "magnificat" => {"topic_thanksgiving", 0.5, 0.3},
              "ave_maris_stella" => feast_annunciation,
              "inviolata" => immaculate,
              "salve_mater" => mercy,
              "tota_pulchra" => immaculate,
              "flos_carmeli" => carmel,
              "angelus" => annunciation,
              "sub_tuum" => mercy,
              "memorare" => {"glorious_assumption", 0.5, 0.3},
              "o_domina_mea" => at_prayer,
              "three_hail_marys" => feast_annunciation,
              "miraculous_medal" => immaculate,
              "mary_after_communion" => visitation,
              "perpetual_help" => mercy,
              "our_lady_of_good_counsel" => sistine,
              "our_lady_of_lourdes" => immaculate,
              "immaculate_heart" => at_prayer,
              "mary_help_of_christians" => mercy,
              "our_lady_of_mount_carmel" => carmel,
              "stabat_mater" => calvary,
              "our_lady_of_sorrows" => sorrows,
              "litany_seven_sorrows" => {"seven_sorrows_pieta", 0.5, 0.35},
              "sorrows_closing_prayer" => calvary,
              # St Joseph
              "ad_te_beate_ioseph" => joseph,
              "memorare_st_joseph" => family,
              "litany_st_joseph" => joseph,
              "st_joseph_workers" => carpenter,
              "st_joseph_happy_death" => happy_death,
              # Angels and Saints
              "angele_dei" => angel,
              "st_michael_prayer" => {"saint_michael", 0.5, 0.3},
              "litany_of_the_saints" => all_saints,
              "st_anne" => {"topic_first_prayers", 0.5, 0.3},
              "st_anthony" => {"saint_anthony", 0.5, 0.35},
              "st_peregrine" => crucified,
              "st_dominic_o_lumen" => rosary,
              "st_francis_before_crucifix" => {"topic_short_prayers", 0.5, 0.3},
              # Advent (design, 15 Nov 2026): Isaiah for the Messiah's titles,
              # Fra Angelico's Annunciation for the waiting it begins
              # King David, as the apps' Advent card hangs it
              "o_antiphons" => {"psalm_king_david", 0.4, 0.3},
              # Murillo's Immaculate Conception, as the apps' Advent card hangs it
              "advent_wreath_collects" => {"season_advent", 0.5, 0.2},
              # Thanksgiving
              "te_deum" => all_saints,
              # For the Church and the Living
              "prayer_for_priests" => bolsena,
              "conversion_of_sinners" => {"saint_paul_conversion", 0.5, 0.6},
              "rosary_closing_prayer" => rosary,
              "prayer_for_family" => family,
              "parents_for_children" => {"children_blessed", 0.5, 0.4},
              # The Sick and the Dying
              "prayer_for_the_sick" => healing,
              "happy_death" => night,
              # In Time of Need
              "prayer_for_travel" => {"prayer_tobias_angel", 0.5, 0.3},
              # The rest, each its own scene
              "act_of_faith" => {"virtue_faith_isaac", 0.45, 0.3},
              "act_of_hope" => {"virtue_hope_dove", 0.5, 0.2},
              "act_of_charity" => {"virtue_charity_samaritan", 0.5, 0.5},
              "after_confession" => healing,
              "angels_prayer_fatima" => angel,
              "pardon_prayer" => angel,
              "before_confession" => {"saint_peter_tears", 0.5, 0.3},
              "examination_of_conscience" => night,
              "the_confession" => {"christ_and_the_adulteress", 0.4, 0.4},
              "confiteor" => {"saint_jerome_penitent", 0.5, 0.3},
              "breathe_in_me" => baptism,
              "seven_gifts" => nicene,
              "secret_of_sanctity" => maino,
              "litany_holy_ghost" => baptism,
              "st_patrick_breastplate" => nicene,
              "da_pacem" => {"shepherds_annunciation", 0.5, 0.25},
              "de_profundis" => david,
              "requiem_aeternam" => {"last_judgment", 0.5, 0.3},
              "fidelium_deus" => teresa,
              "deceased_parents" => {"devotion_holy_souls", 0.5, 0.4},
              "st_gertrude" => {"saint_gertrude", 0.5, 0.35},
              "divine_mercy_chaplet" => mond,
              "jesus_i_trust_in_thee" => {"topic_needs", 0.5, 0.35},
              "my_jesus_mercy" => blind,
              "my_jesus_i_love_thee" => bernard,
              "my_god_and_my_all" => francis,
              "peace_prayer" => francis,
              "divine_praises" => disputation,
              "litany_blessed_sacrament" => host,
              "st_alphonsus_visit" => host,
              "o_salutaris" => bolsena,
              "tantum_ergo" => last_supper,
              "lead_kindly_light" => {"topic_feasts_seasons", 0.5, 0.4},
              "newman_definite_service" => {"saint_matthew_calling", 0.3, 0.45},
              "litany_of_humility" => washing,
              "nada_te_turbe" => teresa,
              "abandonment_foucauld" => {"sorrowful_agony", 0.5, 0.3},
              "generosity_ignatius" => ignatius,
              "suscipe" => ignatius,
              "o_jesus_living_in_mary" => visitation,
              "radiating_christ" => {"luminous_transfiguration", 0.5, 0.25},
              "st_richard" => {"apostles_calling_duccio", 0.5, 0.45},
              "prayer_for_our_country" => {"tribute_money", 0.5, 0.35},
              "prayer_for_the_pope" => {"topic_for_the_living", 0.5, 0.6},
              "st_jude" => {"saint_jude", 0.5, 0.3},
              "st_benedict_medal" => {"saint_benedict", 0.4, 0.35},
              "st_ambrose_before_mass" => {"saint_ambrose", 0.5, 0.3},
              "transfige" => {"saint_bonaventure", 0.5, 0.4}
            }
          )

  @doc "A topic's painting, `{painting name, focal x, focal y}`, by the topic's id."
  def topic_painting(chapter_id) do
    PaintingLibrary.assigned("topic:#{chapter_id}") ||
      resolve(@topics[chapter_id] || @topics[@first_chapter])
  end

  @doc """
  How far down its painting a topic's page opens on a wide screen (0 the
  top, 1 the foot), or nil where the phone's focal point serves there too.
  """
  def topic_wide_focus(chapter_id), do: @wide_topic_focus[chapter_id]

  @doc """
  A prayer's painting on a row, a shelf or its page: its scene where the
  website has it, else its topic's painting.
  """
  def prayer_painting(%__MODULE__{} = book, prayer_id) do
    with nil <- PaintingLibrary.assigned("prayer:#{prayer_id}"),
         nil <- novena_scene(book, prayer_id),
         scene when not is_nil(scene) <- @scenes[prayer_id],
         painting when not is_nil(painting) <- resolve(scene) do
      painting
    else
      {_name, _x, _y} = painting ->
        painting

      _ ->
        # The topic the book prints it under, not the website's Novenas
        case book_home_chapter(book, prayer_id) do
          nil -> @saved
          chapter -> topic_painting(chapter.id)
        end
    end
  end

  # A novena twin's own painting, where the novena names one the site has.
  defp novena_scene(%__MODULE__{novenas: novenas}, prayer_id) do
    case novenas[prayer_id] do
      %{painting: name} when is_binary(name) -> resolve({name, 0.5, 0.3})
      _ -> nil
    end
  end

  @doc "The painting over a season's song to Mary, by the day its season begins."
  def antiphon_painting("advent_eve"), do: {"joyful_nativity", 0.5, 0.35}
  def antiphon_painting("february_2"), do: {"glorious_assumption", 0.5, 0.3}
  def antiphon_painting("easter"), do: resolve({"easter_appears_to_mary", 0.5, 0.55})
  def antiphon_painting(_begins), do: {"glorious_coronation", 0.5, 0.12}

  # The asset itself where the website can draw it, else nil.
  defp resolve({asset, _x, _y} = painting) do
    if MysteryPainting.drawable?(asset), do: painting
  end

  ## Search (PrayerBook.search, PrayerBook.topics(matching:))

  @doc """
  Prayers a search finds. A name answers when every word searched begins
  one of its words ("St Joseph", "loreto", "hail ma"): the title, the list
  title, the Latin title and the names it is looked for by, with "st" and
  "saint" one word. Prayers whose English or Latin holds the whole search
  (four letters or more) come after the names. Each prayer once, in book
  order.
  """
  def search(%__MODULE__{} = book, needle) do
    wanted = search_words(needle, false)

    if wanted == [] do
      []
    else
      phrase = needle |> fold() |> String.trim()

      {named, worded, _seen} =
        for chapter <- book.chapters,
            prayer <- prayers(book, chapter.prayer_ids),
            reduce: {[], [], MapSet.new()} do
          {named, worded, seen} = acc ->
            cond do
              MapSet.member?(seen, prayer.id) ->
                acc

              Enum.any?(names(prayer), &name_answers?(wanted, &1)) ->
                {[prayer | named], worded, MapSet.put(seen, prayer.id)}

              String.length(phrase) >= 4 and words_hold?(prayer, phrase) ->
                {named, [prayer | worded], MapSet.put(seen, prayer.id)}

              true ->
                acc
            end
        end

      Enum.reverse(named) ++ Enum.reverse(worded)
    end
  end

  @doc """
  The chapters a search names as topics: "mary" finds the Blessed
  Virgin's. Every word searched must begin a word of the chapter's title,
  topic, Latin title or search words; "prayer" and the small words count
  for nothing, or every topic would answer "pra".
  """
  def topics(%__MODULE__{chapters: chapters} = book, needle) do
    chapters = chapters ++ List.wrap(novenas_chapter(book))

    wanted = topic_words(needle)

    cond do
      wanted == [] -> []
      String.length(Enum.join(wanted)) < 3 -> []
      String.length(List.last(wanted)) < 2 -> []
      true -> Enum.filter(chapters, &topic_answers?(&1, wanted))
    end
  end

  defp topic_answers?(chapter, wanted) do
    [chapter.title, chapter.topic, chapter.latin_title | chapter.search_words]
    |> Enum.reject(&is_nil/1)
    |> Enum.any?(fn name ->
      words = topic_words(name)

      words != [] and
        Enum.all?(wanted, fn want -> Enum.any?(words, &String.starts_with?(&1, want)) end)
    end)
  end

  defp names(prayer) do
    Enum.reject([prayer.title, prayer.list_title, prayer.latin_title], &is_nil/1) ++
      prayer.search_words
  end

  defp words_hold?(prayer, phrase) do
    String.contains?(fold(prayer.english), phrase) or
      String.contains?(fold(prayer.latin || ""), phrase)
  end

  @doc """
  The words a search asks for, as `search/2` reads them: folded, the
  small words let go unless they are all there is.
  """
  def search_terms(needle), do: search_words(needle, false)

  @doc """
  Whether a name answers the words searched (`search_terms/1`): every word
  begins one of the name's words, "st" and "saint" one word.
  """
  def name_answers?(wanted, name) do
    words = search_words(name, true)

    words != [] and
      Enum.all?(wanted, fn want ->
        Enum.any?(words, &(String.starts_with?(&1, want) or (want == "st" and &1 == "saint")))
      end)
  end

  # In a name, "st" reads as "saint"; searched, it stays as typed. Small
  # words go unless they are all there is.
  defp search_words(text, as_name?) do
    all = text |> words() |> Enum.map(&if(as_name? and &1 == "st", do: "saint", else: &1))

    case Enum.reject(all, &(&1 in @search_stop)) do
      [] -> all
      kept -> kept
    end
  end

  defp topic_words(text), do: text |> words() |> Enum.reject(&(&1 in @topic_stop))

  defp words(text), do: text |> fold() |> String.split(~r/[^\p{L}]+/u, trim: true)

  @doc """
  Text as the searches read it: case and accents let go, and the
  ligatures the Latin is printed with written out, so "regina caeli" finds
  the Regina Cæli, and the older "coel" read as "cael", so "coeli" finds it
  too (SearchText.fold). "St." loses its full stop, so "St Joseph" and
  "St. Joseph" are one however either is written or typed.
  """
  def fold(text) do
    text
    |> :unicode.characters_to_nfd_binary()
    |> String.replace(~r/\p{M}+/u, "")
    |> String.downcase()
    |> String.replace("æ", "ae")
    |> String.replace("œ", "oe")
    |> String.replace("coel", "cael")
    |> String.replace(~r/\bst\./u, "st")
  end

  @doc "Whether two names are one, whatever their case, accents or leading article."
  def same_name?(one, other), do: bare(one) == bare(other)

  defp bare(name) do
    case fold(name) do
      "the " <> rest -> rest
      folded -> folded
    end
  end
end
