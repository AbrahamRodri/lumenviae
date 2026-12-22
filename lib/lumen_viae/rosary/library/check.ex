defmodule LumenViae.Rosary.Library.Check do
  @moduledoc """
  What `priv/library/prayer_book.json`, `priv/library/chant_library.json`,
  `priv/library/consecration.json`, `priv/library/true_devotion.json`,
  `priv/library/carlo_acutis.json`, `priv/library/marian_library.json` and
  `priv/library/spiritual_reading.json` must hold, checked as `LumenViae.Rosary.Library` compiles and again by
  `LumenViae.Curation.ChantUpload` before it rewrites a file.

  Each function takes a file's sections (string keys, as decoded) and
  returns the problems as sentences, `[]` when there are none. What a
  type cannot say is checked here: every id once, every id named exists,
  a prayer's English and Latin pairing line for line, a chant's lines in
  order within its recording, and every chant file carrying its URL, size
  and checksum, the URL content-addressed by that checksum, all on one
  base. An id or a score's file name goes into a device's storage, a
  local path and a bucket key, so it holds only letters, digits, `_` and
  `-`.
  """

  @sha256 ~r/\A[0-9a-f]{64}\z/

  # What a library reading's door may open, beyond its own document's
  # readings, a Prayer Book prayer and a category's mysteries: the acts
  # and the pages both apps have. docs/JSON_API.md, "Reading doors".
  @door_acts ~w(todays_rosary mass consecration)
  @door_pages ~w(marian_library carlo_acutis true_devotion true_devotion_book how_to_pray
                 mysteries_in_scripture)
  @name ~r/\A[A-Za-z0-9_-]+\z/

  @doc "The problems with a Prayer Book document's sections."
  @spec prayer_book_errors(map) :: [String.t()]
  def prayer_book_errors(%{"prayers" => prayers, "chapters" => chapters} = book)
      when is_list(prayers) and is_list(chapters) do
    prayer_ids = Enum.map(prayers, &id/1)

    chapter_ids = Enum.map(chapters, &id/1)

    Enum.flat_map(prayers, &prayer_errors/1) ++
      repeated("prayer", prayer_ids) ++
      unnamed("prayer id", prayer_ids) ++
      Enum.flat_map(chapters, &chapter_errors(&1, MapSet.new(prayer_ids))) ++
      repeated("chapter", chapter_ids) ++
      unnamed("chapter id", chapter_ids) ++
      orders_errors(list(book["orders"]), MapSet.new(prayer_ids), MapSet.new(chapter_ids)) ++
      antiphons_errors(list(book["marian_antiphons"]), MapSet.new(prayer_ids)) ++
      novenas_errors(list(book["novenas"]), prayers, chapters)
  end

  def prayer_book_errors(_document), do: ["the document needs a list of prayers and of chapters"]

  @doc """
  The problems with a Consecration document's sections: phases that run
  from day 1 without a gap, every day once and in order within its
  phase, every prayer a phase names and every prayer named, and feasts
  on dates that exist, in calendar order.
  """
  @spec consecration_errors(map) :: [String.t()]
  def consecration_errors(%{
        "phases" => phases,
        "days" => days,
        "prayers" => prayers,
        "feasts" => feasts
      })
      when is_list(phases) and is_list(days) and is_list(prayers) and is_list(feasts) do
    phase_ids = Enum.map(phases, &id/1)
    prayer_ids = Enum.map(prayers, &id/1)
    feast_ids = Enum.map(feasts, &id/1)
    # The rules across phases read only the phases that are maps; the
    # others are refused one by one, as "a phase needs an id".
    mapped = Enum.filter(phases, &is_map/1)
    named = for phase <- mapped, id <- list(phase["prayer_ids"]), do: id

    Enum.flat_map(phases, &phase_errors(&1, MapSet.new(prayer_ids))) ++
      repeated("phase", phase_ids) ++
      unnamed("phase id", phase_ids) ++
      phase_span_errors(mapped) ++
      days_errors(days, mapped) ++
      Enum.flat_map(prayers, &consecration_prayer_errors/1) ++
      repeated("prayer", prayer_ids) ++
      unnamed("prayer id", prayer_ids) ++
      for(id <- prayer_ids, is_binary(id), id not in named, do: "the prayer #{id} is in no phase") ++
      Enum.flat_map(feasts, &feast_errors/1) ++
      feast_order_errors(feasts) ++
      repeated("feast", feast_ids) ++
      unnamed("feast id", feast_ids)
  end

  def consecration_errors(_document),
    do: ["the document needs a list of phases, of days, of prayers and of feasts"]

  @doc """
  The problems with a True Devotion document's sections: its parts
  numbered 1, 2 and on, every chapter once and in a part there is (or 0,
  the Introduction's), and each chapter's paragraphs numbered from 0 in
  order, each `text` or a `subheading`. A device keeps a reader's place
  by chapter id and paragraph id, so neither may move. The summary page's
  `teaching` is checked as a library shelf (`prayer_ids` are the Prayer
  Book's), and each ejaculatory prayer's English and Latin pair line for
  line.
  """
  @spec true_devotion_errors(map, [String.t()]) :: [String.t()]
  def true_devotion_errors(
        %{
          "about" => about,
          "parts" => parts,
          "chapters" => chapters,
          "teaching" => teaching,
          "ejaculatory_prayers" => prayers
        },
        prayer_ids
      )
      when is_map(about) and is_list(parts) and is_list(chapters) and is_map(teaching) and
             is_list(prayers) do
    numbers = for %{"number" => number} <- parts, do: number
    chapter_ids = Enum.map(chapters, &id/1)

    required(about, ~w(title author translator source_note)) ++
      if(numbers == Enum.to_list(1..length(parts)//1),
        do: [],
        else: ["the parts are numbered 1, 2 and on, in order"]
      ) ++
      Enum.flat_map(chapters, &true_devotion_chapter_errors(&1, [0 | numbers])) ++
      repeated("chapter", chapter_ids) ++
      unnamed("chapter id", chapter_ids) ++
      library_shelves_errors([teaching], prayer_ids) ++
      for(
        prayer <- prayers,
        error <-
          required(prayer, ~w(title english latin)) ++
            pairing_errors(Map.put(prayer, "id", prayer["title"])),
        do: "ejaculatory prayer #{inspect(prayer["title"])}: #{error}"
      )
  end

  def true_devotion_errors(_document, _prayer_ids),
    do: [
      "the document needs an about, a teaching shelf, and a list of parts, of chapters and of ejaculatory prayers"
    ]

  @doc """
  The problems with St. Carlo Acutis's page: its feast on a real date,
  its shelves' readings each once with every door opening something
  there is (`prayer_ids` are the Prayer Book's), and every moment of the
  timeline and habit of the rule naming a reading of the page, a habit's
  act being one an act door may name.
  """
  @spec carlo_acutis_errors(map, [String.t()]) :: [String.t()]
  def carlo_acutis_errors(
        %{
          "feast" => feast,
          "shelves" => shelves,
          "timeline" => timeline,
          "rule" => rule,
          "sayings" => sayings,
          "prayer" => prayer
        },
        prayer_ids
      )
      when is_map(feast) and is_list(shelves) and is_list(timeline) and is_list(rule) and
             is_list(sayings) and is_binary(prayer) do
    reading_ids = for shelf <- shelves, reading <- list(shelf["readings"]), do: id(reading)

    library_feast_errors(feast) ++
      library_shelves_errors(shelves, prayer_ids) ++
      for(
        %{"reading_id" => reading_id} = item <- timeline ++ rule,
        reading_id not in reading_ids,
        do:
          "#{item["title"] || item["name"]} names the reading #{inspect(reading_id)}, which is not on a shelf"
      ) ++
      for(
        %{"act" => act} = habit <- rule,
        act != nil and act not in @door_acts,
        do: "the habit #{habit["name"]} has the act #{inspect(act)}, which no door may name"
      ) ++
      for(saying <- sayings, not is_binary(saying) or saying == "", do: "a saying is empty")
  end

  def carlo_acutis_errors(_document, _prayer_ids),
    do: [
      "the document needs a feast, a list of shelves, of timeline moments, of rule habits and of sayings, and a prayer"
    ]

  @doc """
  The problems with the Marian Library: its shelves as St. Carlo's are
  checked, and its feasts on real dates in the order of the year, each
  with a painting and naming, where it names one, a reading on its shelves.
  """
  @spec marian_library_errors(map, [String.t()]) :: [String.t()]
  def marian_library_errors(%{"feasts" => feasts, "shelves" => shelves}, prayer_ids)
      when is_list(feasts) and is_list(shelves) do
    reading_ids = for shelf <- shelves, reading <- list(shelf["readings"]), do: id(reading)

    library_shelves_errors(shelves, prayer_ids) ++
      Enum.flat_map(feasts, &library_feast_errors/1) ++
      feast_order_errors(feasts) ++
      for(
        feast <- feasts,
        error <- required(feast, ~w(name painting)),
        do: "#{feast["name"]}: #{error}"
      ) ++
      for(
        %{"reading_id" => reading_id} = feast <- feasts,
        reading_id != nil and reading_id not in reading_ids,
        do:
          "the feast #{feast["name"]} names the reading #{inspect(reading_id)}, which is not on a shelf"
      )
  end

  def marian_library_errors(_document, _prayer_ids),
    do: ["the document needs a list of feasts and of shelves"]

  @doc """
  The problems with the Spiritual Reading catalogue: every book id once
  and safe to store, its Gutenberg number, a track mapping the apps know
  (an `offset` exactly when it is `sequential`), every pattern a regular
  expression, and heading overrides on distinct chapters.
  """
  @spec spiritual_reading_errors(map) :: [String.t()]
  def spiritual_reading_errors(%{"books" => books}) when is_list(books) and books != [] do
    ids = Enum.map(books, &id/1)

    repeated("book", ids) ++ unnamed("book id", ids) ++ Enum.flat_map(books, &book_errors/1)
  end

  def spiritual_reading_errors(_document), do: ["the document needs a list of books"]

  defp book_errors(book) do
    parsing = book["parsing"] || %{}
    track = book["track_mapping"] || %{}
    overrides = list(book["heading_overrides"])
    titles = list(book["title_overrides"])

    errors =
      required(book, ~w(id title author blurb)) ++
        optional(book, ~w(translator)) ++
        if(positive?(book["gutenberg_id"]), do: [], else: ["gutenberg_id is a whole number"]) ++
        if(is_nil(book["librivox_id"]) or positive?(book["librivox_id"]),
          do: [],
          else: ["librivox_id is a whole number or null"]
        ) ++
        track_errors(track) ++
        archive_errors(book["archive_recording"]) ++
        required(parsing, ~w(chapter_pattern)) ++
        optional(
          parsing,
          ~w(part_pattern start_pattern stop_pattern note_pattern drop_pattern group_pattern)
        ) ++
        for(
          key <-
            ~w(chapter_pattern part_pattern start_pattern stop_pattern note_pattern drop_pattern group_pattern),
          is_binary(parsing[key]),
          match?({:error, _}, Regex.compile(parsing[key], "u")),
          do: "#{key} is not a regular expression"
        ) ++
        if(is_nil(book["chapter_titles"]), do: [], else: words(book, "chapter_titles")) ++
        for(
          override <- overrides,
          not (is_integer(override["chapter"]) and override["chapter"] >= 0),
          do: "a heading override needs a chapter index from 0"
        ) ++
        for(override <- overrides, error <- required(override, ~w(heading)), do: error) ++
        for(
          override <- titles,
          not (is_integer(override["chapter"]) and override["chapter"] >= 0),
          do: "a title override needs a chapter index from 0"
        ) ++
        for(override <- titles, error <- required(override, ~w(title)), do: error) ++
        for(
          {chapter, count} <- Enum.frequencies(Enum.map(titles, & &1["chapter"])),
          count > 1,
          do: "chapter #{inspect(chapter)} has more than one title override"
        ) ++
        for(
          {chapter, count} <- Enum.frequencies(Enum.map(overrides, & &1["chapter"])),
          count > 1,
          do: "chapter #{inspect(chapter)} has more than one heading override"
        )

    for error <- errors, do: "#{book["id"]}: #{error}"
  end

  # An Internet Archive recording: a name-safe item and credit, each chapter
  # once and in order, never one it calls unread, each read by at least one
  # mp3 file, and a file's start before its end.
  defp archive_errors(nil), do: []

  defp archive_errors(%{"chapters" => chapters, "unread" => unread} = recording)
       when is_list(chapters) and is_list(unread) do
    indexes = Enum.map(chapters, &(is_map(&1) && &1["chapter"]))

    errors =
      required(recording, ~w(item credit)) ++
        unnamed("archive item", [recording["item"]]) ++
        if(
          Enum.all?(indexes, &(is_integer(&1) and &1 >= 0)) and
            indexes == Enum.sort(Enum.uniq(indexes)),
          do: [],
          else: ["its chapters are indexes from 0, each once, in order"]
        ) ++
        if(Enum.all?(unread, &(is_integer(&1) and &1 >= 0)),
          do: [],
          else: ["its unread chapters are indexes from 0"]
        ) ++
        for(index <- indexes, index in unread, do: "chapter #{index} is both read and unread") ++
        for(
          chapter <- chapters,
          error <- archive_chapter_errors(chapter),
          do: "chapter #{inspect(chapter["chapter"])}: #{error}"
        )

    for error <- errors, do: "archive_recording: #{error}"
  end

  defp archive_errors(_recording),
    do: ["archive_recording is null or has chapters and unread lists"]

  defp archive_chapter_errors(%{"files" => [_ | _] = files}) do
    for file <- files, error <- archive_file_errors(file), do: error
  end

  defp archive_chapter_errors(_chapter), do: ["it needs at least one file"]

  defp archive_file_errors(%{"name" => name} = file) when is_binary(name) do
    start = file["start"]
    stop = file["end"]

    if(Regex.match?(~r/\A[A-Za-z0-9_-]+\.mp3\z/, name),
      do: [],
      else: ["the file #{inspect(name)} is an mp3 name of letters, digits, _ and -"]
    ) ++
      if(is_nil(start) or is_nil(stop) or start < stop,
        do: [],
        else: ["#{name} starts after it ends"]
      )
  end

  defp archive_file_errors(file), do: ["a file needs a name: #{inspect(file)}"]

  @track_kinds ~w(none sequential book_chapter_ranges book_spans)

  defp track_errors(%{"kind" => "sequential", "offset" => offset} = track)
       when is_integer(offset),
       do: unread_errors(track)

  defp track_errors(%{"kind" => "sequential"}),
    do: ["a sequential track mapping needs a whole-number offset"]

  defp track_errors(%{"kind" => kind} = track) when kind in @track_kinds do
    if is_nil(track["offset"]) and list(track["unread"]) == [],
      do: unread_errors(track),
      else: ["only a sequential track mapping has an offset or unread chapters"]
  end

  defp track_errors(_track),
    do: ["track_mapping.kind is one of #{Enum.join(@track_kinds, ", ")}"]

  defp unread_errors(track) do
    if is_list(track["unread"]) and Enum.all?(track["unread"], &(is_integer(&1) and &1 >= 0)),
      do: [],
      else: ["track_mapping.unread is a list of chapter indexes from 0"]
  end

  defp positive?(value), do: is_integer(value) and value > 0

  # Shelves of library readings: each shelf and reading id once and safe
  # to store, every door opening something there is, every feast a date.
  defp library_shelves_errors(shelves, prayer_ids) do
    readings = for shelf <- shelves, reading <- list(shelf["readings"]), do: reading
    shelf_ids = Enum.map(shelves, &id/1)
    reading_ids = Enum.map(readings, &id/1)

    targets = %{
      "act" => @door_acts,
      "page" => @door_pages,
      "reading" => reading_ids,
      "prayer" => prayer_ids,
      "mysteries" => LumenViae.Rosary.Categories.slugs()
    }

    for(
      shelf <- shelves,
      list(shelf["readings"]) == [],
      do: "the shelf #{id(shelf)} has no readings"
    ) ++
      repeated("shelf", shelf_ids) ++
      unnamed("shelf id", shelf_ids) ++
      repeated("reading", reading_ids) ++
      unnamed("reading id", reading_ids) ++
      for(
        reading <- readings,
        %{"kind" => kind, "target" => target} <- list(reading["doors"]),
        target not in Map.get(targets, kind, []),
        do:
          "the reading #{id(reading)} has a door #{kind}:#{target}, which opens nothing there is"
      ) ++
      for(
        reading <- readings,
        is_map(reading["feast"]),
        error <- library_feast_errors(reading["feast"]),
        do: "the reading #{id(reading)}: #{error}"
      )
  end

  defp library_feast_errors(%{"month" => month, "day" => day} = feast)
       when is_integer(month) and is_integer(day) do
    # A leap year, so 29 February is a date.
    if match?({:ok, _date}, Date.new(2024, month, day)),
      do: [],
      else: ["the feast #{feast["name"]} on #{month}/#{day} is not a date"]
  end

  defp library_feast_errors(feast), do: ["the feast #{inspect(feast)} needs a month and a day"]

  @doc """
  The problems with a Chant Library document's sections. `prayer_ids`,
  when given, are the ids a chant's `prayer_ids` may name, and `base`,
  when given, is where every chant file must be (the public assets
  bucket's URL); without it, every file must at least share one base.
  """
  @spec chant_library_errors(map, [String.t()] | nil, String.t() | nil) :: [String.t()]
  def chant_library_errors(document, prayer_ids \\ nil, base \\ nil)

  def chant_library_errors(%{"groups" => groups, "chants" => chants} = document, prayer_ids, base)
      when is_list(groups) and is_list(chants) do
    group_ids = Enum.map(groups, &id/1)
    chant_ids = Enum.map(chants, &id/1)
    known_chants = MapSet.new(chant_ids)
    known_prayers = prayer_ids && MapSet.new(prayer_ids)

    placed =
      for group <- groups, part <- list(group["parts"]), id <- list(part["chant_ids"]), do: id

    Enum.flat_map(groups, &group_errors(&1, known_chants)) ++
      repeated("group", group_ids) ++
      Enum.flat_map(chants, &chant_errors(&1, MapSet.new(group_ids), known_prayers)) ++
      repeated("chant", chant_ids) ++
      unnamed("group id", group_ids) ++
      unnamed("chant id", chant_ids) ++
      unnamed("score file", for(chant <- chants, part <- list(chant["score"]), do: part["file"])) ++
      for(id <- chant_ids, id not in placed, do: "the chant #{id} is in no group's parts") ++
      base_errors(chants, base) ++
      sung_errors(document, known_chants)
  end

  def chant_library_errors(_document, _prayer_ids, _base),
    do: ["the document needs a list of groups and of chants"]

  # The feasts, months and occasions, where the document has them (the
  # chant upload checks a file's chants alone): each id once, every chant,
  # occasion and feast named one there is, each month once, each feast's
  # rule one the apps know.
  @feast_rules ~w(fixed easter last_sunday_of_october holy_name)
  @step_kinds ~w(chant antiphon_of_the_season)

  defp sung_errors(document, known_chants) do
    feasts = list(document["feasts"])
    occasions = list(document["occasions"])
    months = list(document["months"])
    feast_ids = Enum.map(feasts, &id/1)
    occasion_ids = Enum.map(occasions, &id/1)

    repeated("feast", feast_ids) ++
      unnamed("feast id", feast_ids) ++
      repeated("occasion", occasion_ids) ++
      unnamed("occasion id", occasion_ids) ++
      Enum.flat_map(feasts, &chant_feast_errors(&1, known_chants)) ++
      Enum.flat_map(occasions, &occasion_errors(&1, known_chants)) ++
      Enum.flat_map(months, &month_errors(&1, known_chants, occasion_ids, feast_ids)) ++
      for(
        {month, count} <- Enum.frequencies(Enum.map(months, & &1["month"])),
        count > 1,
        do: "month #{inspect(month)} is listed more than once"
      )
  end

  defp chant_feast_errors(feast, known_chants) do
    rule = feast["rule"] || %{}

    errors =
      required(feast, ~w(name chant_id painting)) ++
        unknown("chant", [feast["chant_id"]], known_chants) ++
        case rule["kind"] do
          "fixed" -> fixed_date_errors(rule["month"], rule["day"])
          "easter" -> easter_errors(rule["days_from_easter"])
          kind when kind in @feast_rules -> []
          _other -> ["its rule is one of #{Enum.join(@feast_rules, ", ")}"]
        end

    for error <- errors, do: "the feast #{feast["id"]}: #{error}"
  end

  defp easter_errors(days) when is_integer(days), do: []
  defp easter_errors(_days), do: ["an easter rule needs days_from_easter"]

  # A leap year, so 29 February is a date.
  defp fixed_date_errors(month, day) when is_integer(month) and is_integer(day) do
    if match?({:ok, _date}, Date.new(2023, month, day)),
      do: [],
      else: ["#{month}/#{day} is not a date every year has"]
  end

  defp fixed_date_errors(_month, _day), do: ["a fixed rule needs a month and a day"]

  defp occasion_errors(occasion, known_chants) do
    blocks = list(occasion["blocks"])
    steps = for block <- blocks, step <- list(block["steps"]), do: step

    errors =
      required(occasion, ~w(title note painting)) ++
        if(blocks == [], do: ["it has no blocks"], else: []) ++
        for(block <- blocks, list(block["steps"]) == [], do: "a block has no steps") ++
        for(
          block <- blocks,
          not (is_integer(block["rounds"]) and block["rounds"] >= 1),
          do: "a block's rounds is a whole number from 1"
        ) ++
        for(
          step <- steps,
          step["kind"] not in @step_kinds,
          do: "a step's kind is chant or antiphon_of_the_season"
        ) ++
        for(
          step <- steps,
          not (is_integer(step["times"]) and step["times"] >= 1),
          do: "a step's times is a whole number from 1"
        ) ++
        unknown(
          "chant",
          for(%{"kind" => "chant"} = step <- steps, do: step["chant_id"]),
          known_chants
        )

    for error <- errors, do: "the occasion #{occasion["id"]}: #{error}"
  end

  defp month_errors(month, known_chants, occasion_ids, feast_ids) do
    errors =
      if(month["month"] in 1..12, do: [], else: ["month is 1 to 12"]) ++
        required(month, ~w(title)) ++
        unknown("chant", list(month["chant_ids"]), known_chants) ++
        unknown(
          "occasion",
          Enum.reject([month["occasion_id"]], &is_nil/1),
          MapSet.new(occasion_ids)
        ) ++
        unknown("feast", Enum.reject([month["feast_id"]], &is_nil/1), MapSet.new(feast_ids))

    for error <- errors, do: "month #{inspect(month["month"])}: #{error}"
  end

  # The Prayer Book

  defp prayer_errors(%{"id" => id} = prayer) when is_binary(id) do
    errors =
      required(prayer, ~w(title english)) ++
        optional(prayer, ~w(latin_title origin note latin list_title english_name)) ++
        may_hold(prayer, ~w(short_credit)) ++
        origin_credit_errors(prayer) ++
        words(prayer, "search_words")

    Enum.map(errors, &"the prayer #{id}: #{&1}") ++ pairing_errors(prayer)
  end

  defp prayer_errors(prayer), do: ["a prayer needs an id: #{inspect(prayer)}"]

  # Whether the origin is a credit owed at the foot of the prayer's page (an
  # author, a book, a publisher), not only a tradition and a century.
  defp origin_credit_errors(%{"origin_credit" => true, "origin" => origin})
       when is_binary(origin) and origin != "",
       do: []

  defp origin_credit_errors(%{"origin_credit" => true}),
    do: ["origin_credit is true, but there is no origin to credit"]

  defp origin_credit_errors(%{"origin_credit" => false}), do: []
  defp origin_credit_errors(_prayer), do: ["origin_credit is true or false"]

  defp chapter_errors(%{"id" => id} = chapter, prayer_ids) when is_binary(id) do
    errors =
      required(chapter, ~w(numeral title latin_title topic)) ++
        optional(chapter, ~w(note)) ++
        words(chapter, "search_words") ++
        words(chapter, "prayer_ids") ++
        unknown("prayer", list(chapter["prayer_ids"]), prayer_ids) ++
        repeated("prayer", list(chapter["prayer_ids"])) ++
        sections_errors(chapter, prayer_ids)

    Enum.map(errors, &"the chapter #{id}: #{&1}")
  end

  defp chapter_errors(chapter, _prayer_ids), do: ["a chapter needs an id: #{inspect(chapter)}"]

  # An order names only the book's prayers and chapters, each order once.
  # Only the ids are checked here; the type checks the rest.
  defp orders_errors(orders, prayer_ids, chapter_ids) do
    ids = Enum.map(orders, &id/1)

    Enum.flat_map(orders, &order_errors(&1, prayer_ids, chapter_ids)) ++
      repeated("order", ids) ++
      unnamed("order id", ids)
  end

  defp order_errors(%{"id" => id} = order, prayer_ids, chapter_ids) when is_binary(id) do
    eastertide = order["in_eastertide"] || %{}
    chapter = order["chapter_id"]

    errors =
      words(order, "prayer_ids") ++
        if([] in [order["prayer_ids"], eastertide["prayer_ids"]],
          do: ["it needs at least one prayer"],
          else: []
        ) ++
        unknown("prayer", list(order["prayer_ids"]), prayer_ids) ++
        unknown("prayer", list(eastertide["prayer_ids"]), prayer_ids) ++
        if(is_nil(chapter), do: [], else: unknown("chapter", [chapter], chapter_ids))

    Enum.map(errors, &"the order #{id}: #{&1}")
  end

  defp order_errors(order, _prayer_ids, _chapter_ids),
    do: ["an order needs an id: #{inspect(order)}"]

  @doc """
  The problems with a Prayer Book's novenas against the chant library: each
  of a novena's `chant_ids` names one of `chant_ids`, the library's chants.
  """
  @spec novena_chant_errors(map, [String.t()]) :: [String.t()]
  def novena_chant_errors(book, chant_ids) do
    known = MapSet.new(chant_ids)

    for novena <- list(book["novenas"]),
        error <- unknown("chant", list(novena["chant_ids"]), known),
        do: "the novena #{id(novena)}: #{error}"
  end

  # A novena: its id once, its twin and chapter ones the book has, its days
  # numbered 1 to its length, each part either a book prayer or its own
  # words (said a whole number of times, with any prayer said instead of it
  # one the book has), and every word of its own in the twin, word for
  # word, so the two never drift. A feast, when it has one, is a rule the apps know; its
  # painting file, when it has one, is content-addressed.
  defp novenas_errors(novenas, prayers, chapters) do
    ids = Enum.map(novenas, &id/1)
    english = Map.new(prayers, &{id(&1), &1["english"]})
    chapters = Map.new(chapters, &{id(&1), list(&1["prayer_ids"])})

    Enum.flat_map(novenas, &novena_errors(&1, english, chapters)) ++
      repeated("novena", ids) ++
      unnamed("novena id", ids) ++
      for(
        {part_id, texts} <-
          Enum.group_by(
            for(
              novena <- novenas,
              day <- list(novena["days"]),
              part <- list(day["parts"]),
              is_binary(part["id"]),
              do: part
            ),
            & &1["id"],
            & &1["text"]
          ),
        length(Enum.uniq(texts)) > 1,
        do: "the novena part id #{inspect(part_id)} is repeated with other words"
      ) ++
      unnamed(
        "novena part id",
        for(
          novena <- novenas,
          day <- list(novena["days"]),
          part <- list(day["parts"]),
          do: part["id"]
        )
      )
  end

  defp novena_errors(%{"id" => id} = novena, english, chapters) when is_binary(id) do
    twin = english[novena["prayer_id"]]
    days = list(novena["days"])
    chapter = chapters[novena["chapter_id"]]

    # A saved place is (day, part id), so a day names each id once.
    errors =
      required(novena, ~w(title detail)) ++
        unknown("prayer", [novena["prayer_id"]], MapSet.new(Map.keys(english))) ++
        unknown("chapter", [novena["chapter_id"]], MapSet.new(Map.keys(chapters))) ++
        if(is_nil(chapter) or novena["prayer_id"] in chapter,
          do: [],
          else: ["its chapter #{novena["chapter_id"]} does not name its twin"]
        ) ++
        novena_days_errors(days, novena["length"]) ++
        novena_feast_errors(novena["feast"]) ++
        novena_art_errors(novena["art"], id) ++
        for(
          day <- days,
          part <- list(day["parts"]),
          error <- novena_part_errors(part, english, twin),
          do: "day #{inspect(day["number"])}: #{error}"
        ) ++
        for(
          day <- days,
          error <-
            repeated(
              "part",
              for(part <- list(day["parts"]), is_binary(part["id"]), do: part["id"])
            ),
          do: "day #{inspect(day["number"])}: #{error}"
        )

    Enum.map(errors, &"the novena #{id}: #{&1}")
  end

  defp novena_errors(novena, _english, _chapters),
    do: ["a novena needs an id: #{inspect(novena, limit: 3)}"]

  defp novena_days_errors([_ | _] = days, length) when is_integer(length) and length > 0 do
    numbers = Enum.map(days, &(is_map(&1) && &1["number"]))

    if numbers == Enum.to_list(1..length),
      do: [],
      else: ["its days are numbered 1 to its length, #{length}, in order"]
  end

  defp novena_days_errors(_days, _length), do: ["it needs a length above zero and its days"]

  defp novena_feast_errors(nil), do: []

  defp novena_feast_errors(rule) when is_map(rule) do
    case rule["kind"] do
      "fixed" -> fixed_date_errors(rule["month"], rule["day"])
      "easter" -> easter_errors(rule["days_from_easter"])
      kind when kind in @feast_rules -> []
      _other -> ["its feast rule is one of #{Enum.join(@feast_rules, ", ")}"]
    end
  end

  defp novena_feast_errors(_rule), do: ["its feast is a rule or null"]

  defp novena_art_errors(nil, _id), do: []

  defp novena_art_errors(art, id) when is_map(art) do
    stem = "novena_" <> id
    extension = "." <> (art["url"] |> to_string() |> Path.extname() |> String.trim_leading("."))

    file_errors("its painting", art, stem, extension) ++
      for error <- required(art, ~w(credit)), do: "its painting's #{error}"
  end

  defp novena_art_errors(_art, _id), do: ["its art is a file or null"]

  defp novena_part_errors(%{"kind" => "rosary"} = part, _english, _twin) do
    decades = part["decades"]

    if is_list(decades) and decades != [] and Enum.all?(decades, &(&1 in 1..5)) and
         decades == Enum.sort(Enum.uniq(decades)) and
         Enum.all?(~w(prayer_id or_prayer_id text id title times source), &is_nil(part[&1])),
       do: [],
       else: ["a rosary part holds only its decades, 1 to 5 in order"]
  end

  defp novena_part_errors(%{"decades" => decades}, _english, _twin) when not is_nil(decades),
    do: ["only a rosary part has decades"]

  defp novena_part_errors(%{"prayer_id" => _, "text" => _} = part, english, twin) do
    times = part["times"]
    instead = part["or_prayer_id"]

    novena_words_errors(part, english, twin) ++
      if(is_nil(times) or (is_integer(times) and times >= 1),
        do: [],
        else: ["a part's times is a whole number from 1, or null"]
      ) ++
      if(is_nil(instead),
        do: [],
        else: unknown("prayer", [instead], MapSet.new(Map.keys(english)))
      )
  end

  defp novena_part_errors(_part, _english, _twin),
    do: ["a part holds either a prayer_id or its own text, not both or neither"]

  defp novena_words_errors(%{"prayer_id" => prayer, "text" => text} = part, english, twin) do
    cond do
      is_binary(prayer) and is_nil(text) ->
        unknown("prayer", [prayer], MapSet.new(Map.keys(english))) ++
          if(is_nil(part["id"]) and is_nil(part["title"]),
            do: [],
            else: ["a part that names a prayer has no id or title of its own"]
          )

      is_nil(prayer) and is_binary(text) ->
        required(part, ~w(id kind text)) ++
          if(is_binary(twin) and String.trim(text) != "" and String.contains?(twin, text),
            do: [],
            else: ["the words of #{part["id"]} are not in the twin prayer, word for word"]
          )

      true ->
        ["a part holds either a prayer_id or its own text, not both or neither"]
    end
  end

  # The four songs, each a prayer of the book, each season once.
  defp antiphons_errors(antiphons, prayer_ids) do
    named = for %{"prayer_id" => id} <- antiphons, do: id
    seasons = for %{"begins" => begins} <- antiphons, do: begins

    unknown("prayer", named, prayer_ids) ++
      repeated("song to Mary", named) ++
      for {begins, count} <- Enum.frequencies(seasons),
          count > 1,
          do: "two songs to Mary begin on #{begins}"
  end

  # A chapter's sub-headings, in order. A prayer may stand under two, and
  # the chapter's own prayer_ids is their union, each prayer once, in the
  # order it first stands.
  defp sections_errors(%{"sections" => []}, _prayer_ids), do: ["it needs at least one section"]

  defp sections_errors(%{"sections" => sections} = chapter, prayer_ids) when is_list(sections) do
    errors =
      Enum.flat_map(sections, fn
        %{"title" => title, "prayer_ids" => ids} when is_binary(title) and is_list(ids) ->
          if title == "" or not Enum.all?(ids, &is_binary/1) or ids == [] do
            ["the section #{inspect(title)} needs a title and prayer ids"]
          else
            unknown("prayer", ids, prayer_ids)
          end

        section ->
          ["a section needs a title and prayer ids: #{inspect(section)}"]
      end)

    union =
      sections
      |> Enum.flat_map(&list(&1["prayer_ids"]))
      |> Enum.filter(&is_binary/1)
      |> Enum.uniq()

    cond do
      errors != [] -> errors
      union == chapter["prayer_ids"] -> []
      true -> ["its prayer_ids are not its sections' prayers, each once, in order"]
    end
  end

  defp sections_errors(_chapter, _prayer_ids), do: ["it needs a list of sections"]

  # The Chant Library

  defp group_errors(%{"id" => id} = group, chant_ids) when is_binary(id) do
    errors =
      required(group, ~w(title)) ++
        optional(group, ~w(note)) ++
        case group["parts"] do
          [_ | _] = parts ->
            Enum.flat_map(parts, fn
              %{"chant_ids" => [_ | _] = ids} = part ->
                optional(part, ~w(title note)) ++ unknown("chant", ids, chant_ids)

              part ->
                ["a part needs chant ids: #{inspect(part)}"]
            end)

          _other ->
            ["it needs parts"]
        end

    Enum.map(errors, &"the group #{id}: #{&1}")
  end

  defp group_errors(group, _chant_ids), do: ["a group needs an id: #{inspect(group)}"]

  defp chant_errors(%{"id" => id} = chant, group_ids, prayer_ids) when is_binary(id) do
    errors =
      required(chant, ~w(group_id latin_title english_title detail source_url)) ++
        optional(chant, ~w(setting)) ++
        words(chant, "prayer_ids") ++
        unknown("group", List.wrap(chant["group_id"]), group_ids) ++
        if(prayer_ids, do: unknown("prayer", list(chant["prayer_ids"]), prayer_ids), else: []) ++
        duration_errors(chant) ++
        audio_errors(chant) ++
        score_errors(chant) ++
        lines_errors(chant)

    Enum.map(errors, &"the chant #{id}: #{&1}")
  end

  defp chant_errors(chant, _group_ids, _prayer_ids),
    do: ["a chant needs an id: #{inspect(chant)}"]

  defp duration_errors(%{"duration" => duration}) when is_number(duration) and duration > 0,
    do: []

  defp duration_errors(_chant), do: ["its duration is a number of seconds above zero"]

  defp audio_errors(%{"id" => id, "audio" => audio}) when is_map(audio),
    do: file_errors("its audio", audio, "chants/audio/#{id}", ".m4a")

  defp audio_errors(_chant), do: ["it needs its audio: a url, bytes and a sha256"]

  defp score_errors(%{"score" => score}) when is_list(score) do
    Enum.flat_map(score, fn
      %{"file" => file, "caption" => caption, "aspect_ratio" => ratio} = part
      when is_binary(file) and is_binary(caption) and is_number(ratio) and ratio > 0 ->
        file_errors("its score #{file}", part, "chants/scores/#{file}", ".lvscore") ++
          system_ends_errors(file, part["system_ends"])

      part ->
        ["a score part needs a file, a caption and an aspect ratio above zero: #{inspect(part)}"]
    end)
  end

  defp score_errors(_chant), do: ["it needs a list of score parts"]

  # A page's rows tile it from top to bottom: each ends lower than the one
  # before it, and the last at the page's foot. None measured is [].
  defp system_ends_errors(_file, ends) when ends in [nil, []], do: []

  defp system_ends_errors(file, ends) when is_list(ends) do
    rising = Enum.all?(ends, &is_number/1) and ends == Enum.uniq(Enum.sort(ends))

    if rising and hd(ends) > 0 and List.last(ends) == 1.0,
      do: [],
      else: ["its score #{file}'s system_ends rise from above 0 to 1"]
  end

  defp system_ends_errors(file, _ends), do: ["its score #{file} needs its system_ends, a list"]

  # A chant file is content-addressed: its URL ends in its name and the
  # first twelve characters of its checksum, so a changed file is a new
  # URL and a client caches by URL.
  defp file_errors(what, %{"url" => url, "bytes" => bytes, "sha256" => sha256}, stem, extension)
       when is_binary(url) and is_integer(bytes) and bytes > 0 and is_binary(sha256) do
    cond do
      not Regex.match?(@sha256, sha256) ->
        ["#{what}'s sha256 is 64 lowercase hex characters"]

      not String.starts_with?(url, "https://") ->
        ["#{what}'s url is https"]

      not String.ends_with?(url, "/#{stem}-#{binary_part(sha256, 0, 12)}#{extension}") ->
        ["#{what}'s url does not end in #{stem}-<first 12 of its sha256>#{extension}"]

      true ->
        []
    end
  end

  defp file_errors(what, _file, _stem, _extension),
    do: ["#{what} needs a url, bytes above zero and a sha256"]

  defp lines_errors(%{"lines" => lines, "duration" => duration} = chant)
       when is_list(lines) and is_number(duration) do
    score = chant["score"]

    shaped =
      Enum.all?(lines, fn
        %{"latin" => latin, "english" => english, "start" => start, "end" => finish} = line ->
          is_binary(latin) and is_binary(english) and is_number(start) and is_number(finish) and
            (is_nil(line["part"]) or is_integer(line["part"])) and
            (is_nil(line["system"]) or is_integer(line["system"]))

        _line ->
          false
      end)

    cond do
      not shaped ->
        ["every line needs its latin, english, start, end, a part or null and a system or null"]

      Enum.any?(lines, &(&1["start"] < 0 or &1["start"] > &1["end"] or &1["end"] > duration)) ->
        ["every line starts before it ends, within the recording"]

      Enum.map(lines, & &1["start"]) != Enum.sort(Enum.map(lines, & &1["start"])) ->
        ["its lines are in the order they are sung"]

      # A line's part is the score page it is sung from, counting from 0.
      Enum.any?(lines, &(&1["part"] && &1["part"] not in 0..(length(list(score)) - 1)//1)) ->
        ["a line's part is one of its score pages, counting from 0"]

      # A line's system is a row of the page it is sung from.
      Enum.any?(lines, &(&1["system"] && not system_on_page?(&1, list(score)))) ->
        ["a line's system is one of the rows of its score page, counting from 0"]

      true ->
        []
    end
  end

  defp lines_errors(%{"lines" => lines}) when is_list(lines), do: []
  defp lines_errors(_chant), do: ["it needs a list of lines"]

  defp system_on_page?(%{"part" => part, "system" => system}, score) when is_integer(part) do
    case Enum.at(score, part) do
      %{"system_ends" => ends} when is_list(ends) -> system in 0..(length(ends) - 1)//1
      _page -> false
    end
  end

  defp system_on_page?(_line, _score), do: false

  # Every chant file's URL, without its `/chants/...` path: one base for
  # all, and `base` when given.
  defp base_errors(chants, base) do
    urls =
      for chant <- chants,
          file <- [chant["audio"] | list(chant["score"])],
          is_map(file) and is_binary(file["url"]),
          do: file["url"]

    bases = urls |> Enum.map(&(String.split(&1, "/chants/") |> hd())) |> Enum.uniq()

    cond do
      base && bases not in [[], [base]] ->
        ["every chant file's url starts with #{base}/chants/; found #{Enum.join(bases, ", ")}"]

      length(bases) > 1 ->
        ["every chant file is on one base; found #{Enum.join(bases, ", ")}"]

      true ->
        []
    end
  end

  # The Consecration

  defp phase_errors(%{"id" => id} = phase, prayer_ids) when is_binary(id) do
    errors =
      required(phase, ~w(name subtitle painting)) ++
        words(phase, "prayer_ids") ++
        unknown("prayer", list(phase["prayer_ids"]), prayer_ids) ++
        phase_prayers_errors(phase) ++
        phase_days_errors(phase)

    Enum.map(errors, &"the phase #{id}: #{&1}")
  end

  defp phase_errors(phase, _prayer_ids), do: ["a phase needs an id: #{inspect(phase)}"]

  defp phase_prayers_errors(%{"prayer_ids" => [_ | _]}), do: []
  defp phase_prayers_errors(_phase), do: ["it needs prayers"]

  defp phase_days_errors(%{"first_day" => first, "last_day" => last})
       when is_integer(first) and is_integer(last) and first <= last,
       do: []

  defp phase_days_errors(_phase),
    do: ["its first_day and last_day are whole numbers, the first no later than the last"]

  # The phases run from day 1, each starting the day after the last ends.
  defp phase_span_errors(phases) do
    starts = Enum.map(phases, & &1["first_day"])

    after_each =
      Enum.map(Enum.drop(phases, -1), &(is_integer(&1["last_day"]) and &1["last_day"] + 1))

    if starts == [1 | after_each],
      do: [],
      else: ["the phases run from day 1 without a gap or an overlap, in order"]
  end

  defp days_errors(days, phases) do
    ranges = Map.new(phases, &{&1["id"], {&1["first_day"], &1["last_day"]}})

    last =
      case List.last(phases) do
        %{"last_day" => last} when is_integer(last) -> last
        _other -> 0
      end

    numbers =
      if Enum.map(days, &(is_map(&1) && &1["number"])) == Enum.to_list(1..last//1),
        do: [],
        else: ["the days are numbered 1 to the last phase's last day, each once, in order"]

    numbers ++ Enum.flat_map(days, &day_errors(&1, ranges))
  end

  defp day_errors(%{"number" => number} = day, ranges) when is_integer(number) do
    errors =
      required(day, ~w(title journal_prompt)) ++
        case Map.fetch(ranges, day["phase_id"]) do
          {:ok, {first, last}} when is_integer(first) and is_integer(last) ->
            if number in first..last//1,
              do: [],
              else: ["it falls outside its phase #{day["phase_id"]}"]

          _other ->
            ["names the phase #{inspect(day["phase_id"])}, which does not exist"]
        end ++ readings_errors(day["readings"])

    Enum.map(errors, &"the day #{number}: #{&1}")
  end

  defp day_errors(day, _ranges), do: ["a day needs a number: #{inspect(day)}"]

  defp readings_errors([_ | _] = readings) do
    orders = Enum.map(readings, &(is_map(&1) && &1["order"]))

    Enum.flat_map(readings, fn
      reading when is_map(reading) ->
        required(reading, ~w(title text)) ++ optional(reading, ~w(source))

      reading ->
        ["a reading is a map: #{inspect(reading)}"]
    end) ++
      if orders == Enum.to_list(1..length(readings)),
        do: [],
        else: ["its readings are in order, numbered from 1"]
  end

  defp readings_errors(_readings), do: ["it needs readings"]

  defp consecration_prayer_errors(%{"id" => id} = prayer) when is_binary(id) do
    errors = required(prayer, ~w(title english)) ++ optional(prayer, ~w(latin_title latin))

    Enum.map(errors, &"the prayer #{id}: #{&1}") ++ pairing_errors(prayer)
  end

  defp consecration_prayer_errors(prayer), do: ["a prayer needs an id: #{inspect(prayer)}"]

  defp feast_errors(%{"id" => id} = feast) when is_binary(id) do
    errors =
      required(feast, ~w(name description)) ++
        case feast do
          # A leap year, so 29 February is a date.
          %{"month" => month, "day" => day} when is_integer(month) and is_integer(day) ->
            if match?({:ok, _date}, Date.new(2024, month, day)),
              do: [],
              else: ["#{month}/#{day} is not a date"]

          _other ->
            ["it needs a month and a day"]
        end

    Enum.map(errors, &"the feast #{id}: #{&1}")
  end

  defp feast_errors(feast), do: ["a feast needs an id: #{inspect(feast)}"]

  # A chooser lists the feasts in the order they fall in the year.
  defp feast_order_errors(feasts) do
    dates = for %{"month" => month, "day" => day} <- feasts, do: {month, day}

    if dates == Enum.sort(dates),
      do: [],
      else: ["the feasts are in calendar order"]
  end

  # Shared

  # A prayer's English and Latin pair line for line, blank lines included.
  defp pairing_errors(%{"id" => id, "english" => english, "latin" => latin})
       when is_binary(english) and is_binary(latin) do
    english_lines = english |> String.split("\n") |> length()
    latin_lines = latin |> String.split("\n") |> length()

    if english_lines == latin_lines,
      do: [],
      else: [
        "the prayer #{id} has #{english_lines} English lines and #{latin_lines} Latin; the two pair line for line, blank lines included"
      ]
  end

  defp pairing_errors(_prayer), do: []

  defp true_devotion_chapter_errors(%{"id" => id} = chapter, parts) when is_binary(id) do
    paragraphs = list(chapter["paragraphs"])

    errors =
      required(chapter, ~w(title)) ++
        if(chapter["part"] in parts, do: [], else: ["its part is not one of the parts"]) ++
        if(paragraphs == [], do: ["it has no paragraphs"], else: []) ++
        if(Enum.map(paragraphs, &id/1) == Enum.to_list(0..(length(paragraphs) - 1)//1),
          do: [],
          else: ["its paragraphs are numbered 0, 1, 2 and on, in order"]
        ) ++
        for(
          paragraph <- paragraphs,
          paragraph["kind"] not in ~w(text subheading),
          do: "paragraph #{inspect(id(paragraph))} is neither text nor a subheading"
        ) ++
        for(
          paragraph <- paragraphs,
          error <- required(paragraph, ~w(text)),
          do: "paragraph #{inspect(id(paragraph))}: #{error}"
        )

    for error <- errors, do: "chapter #{id}: #{error}"
  end

  defp true_devotion_chapter_errors(chapter, _parts),
    do: ["a chapter needs an id: #{inspect(chapter, limit: 3)}"]

  defp id(%{"id" => id}), do: id
  defp id(_other), do: nil

  defp list(value) when is_list(value), do: value
  defp list(_value), do: []

  defp required(map, keys) do
    for key <- keys,
        not (is_binary(map[key]) and String.trim(map[key]) != ""),
        do: "#{key} is required text"
  end

  # A key added later: absent, null or text.
  defp may_hold(map, keys) do
    for key <- keys,
        Map.has_key?(map, key) and not (is_nil(map[key]) or is_binary(map[key])),
        do: "#{key} is text or null"
  end

  defp optional(map, keys) do
    for key <- keys,
        not Map.has_key?(map, key) or not (is_nil(map[key]) or is_binary(map[key])),
        do: "#{key} is text or null"
  end

  defp words(map, key) do
    case map[key] do
      words when is_list(words) ->
        if Enum.all?(words, &(is_binary(&1) and &1 != "")), do: [], else: ["#{key} holds text"]

      _other ->
        ["#{key} is a list"]
    end
  end

  defp unknown(kind, ids, known) do
    for id <- ids,
        not MapSet.member?(known, id),
        do: "names the #{kind} #{inspect(id)}, which does not exist"
  end

  defp unnamed(kind, names) do
    for name <- names,
        is_binary(name),
        not Regex.match?(@name, name),
        do: "the #{kind} #{inspect(name)} may hold only letters, digits, _ and -"
  end

  defp repeated(kind, ids) do
    for {id, count} <- Enum.frequencies(ids),
        count > 1,
        do: "the #{kind} id #{inspect(id)} is repeated"
  end
end
