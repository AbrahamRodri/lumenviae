defmodule LumenViae.Rosary.PrayerBook.Book do
  @moduledoc """
  The Prayer Book as it stands: what `LumenViae.Rosary.PrayerBook` serves.

  The words are rows, edited in the console: `LumenViae.Rosary.BookPrayer`,
  `BookChapter`, `BookOrder`, `BookAntiphon` and `BookNovena`. `open/1`
  fills them once from `priv/library/prayer_book.json`
  (`LumenViae.Rosary.Library`). Until it has run, that file is the book;
  afterwards the file is only where the book began, and a change to it
  reaches nobody.

  `current/0` is asked for by every page and API request that touches the
  book, so the whole book is built once for each version and kept; a
  request otherwise costs one small read, of the edition
  (`LumenViae.Rosary.LibraryEdition`).
  """

  alias LumenViae.Rosary.BookAntiphon
  alias LumenViae.Rosary.BookChapter
  alias LumenViae.Rosary.BookNovena
  alias LumenViae.Rosary.BookOrder
  alias LumenViae.Rosary.BookPrayer
  alias LumenViae.Rosary.Content
  alias LumenViae.Rosary.Library
  alias LumenViae.Rosary.Library.Check
  alias LumenViae.Rosary.Library.Section
  alias LumenViae.Rosary.LibraryEdition
  alias LumenViae.Rosary.Types

  # Each section's rows, the type it is served as, and the field the row's
  # key is served under.
  @sections [
    {"prayers", BookPrayer, Types.BookPrayer, :id},
    {"chapters", BookChapter, Types.PrayerBookChapter, :id},
    {"orders", BookOrder, Types.PrayerOrder, :id},
    {"marian_antiphons", BookAntiphon, Types.MarianAntiphon, :prayer_id},
    {"novenas", BookNovena, Types.Novena, :id}
  ]

  @typedoc """
  `sections` as the file holds them (string keys), `served` the same cast to
  their types, and the version and date of both.
  """
  @type t :: %{
          sections: map,
          served: map,
          version: String.t(),
          updated_at: DateTime.t()
        }

  @doc "The book as it stands."
  @spec current() :: t
  def current do
    case edition([]) do
      nil -> shipped()
      edition -> kept(edition)
    end
  end

  @doc """
  The book a read of `LumenViae.Rosary.PrayerBook` was answered with, which
  it carries, so that one answer never mixes two versions.
  """
  @spec of(struct) :: t
  def of(record), do: Ash.Resource.get_metadata(record, :book) || current()

  @doc "Whether the book is in the database, and so can be edited."
  @spec open?(keyword) :: boolean
  def open?(opts \\ []), do: edition(opts) != nil

  @doc "The book as its file holds it."
  @spec shipped() :: t
  def shipped do
    sections = Library.sections(:prayer_book)

    :prayer_book
    |> Library.stamp()
    |> Map.merge(%{
      sections: sections,
      served: Map.new(sections, fn {name, _} -> {name, Library.served(:prayer_book, name)} end)
    })
  end

  defp edition(opts) do
    LibraryEdition
    |> Ash.Query.for_read(:for_document, %{document: "prayer_book"}, opts)
    |> Ash.read_one!()
  end

  # One book is kept, the latest, under the version its edition names.
  defp kept(%{version: version, updated_at: updated_at} = edition) do
    case :persistent_term.get(__MODULE__, nil) do
      {^version, book} -> Map.put(book, :updated_at, updated_at)
      _older -> edition |> build() |> Map.put(:updated_at, updated_at)
    end
  end

  # The edition is read again after the rows: a write between the two would
  # otherwise keep the new words under the old version. The version served
  # is the rows' own, so a release that serves a new field gives the book a
  # new version without a write.
  defp build(%{version: version}) do
    sections = read([])

    case edition([]) do
      %{version: ^version} ->
        {:ok, served} = cast(sections)
        book = %{sections: sections, served: served, version: version(sections)}
        :persistent_term.put(__MODULE__, {version, book})
        book

      nil ->
        shipped()

      newer ->
        build(newer)
    end
  end

  @doc "The rows as the file's sections: string keys throughout."
  @spec read(keyword) :: map
  def read(opts) do
    Map.new(@sections, fn {name, resource, type, key} ->
      rows = resource |> Ash.Query.for_read(:in_order, %{}, opts) |> Ash.read!()
      {name, Enum.map(rows, &(&1 |> served(type, key) |> Section.plain()))}
    end)
  end

  defp served(row, type, key) do
    type |> struct(Map.from_struct(row)) |> Map.put(key, row.key) |> derive()
  end

  defp derive(%Types.PrayerBookChapter{sections: sections} = chapter),
    do: %{chapter | prayer_ids: sections |> Enum.flat_map(& &1.prayer_ids) |> Enum.uniq()}

  defp derive(%Types.Novena{days: days} = novena), do: %{novena | length: length(days)}
  defp derive(entry), do: entry

  @doc "A fingerprint of the sections, as a library document's."
  @spec version(map) :: String.t()
  def version(sections), do: Content.version(sections)

  @doc """
  What is wrong with a book, as sentences, `[]` when nothing is: the checks
  its file is held to when it compiles, and that no prayer another library
  document or the Rosary itself names is missing.
  """
  @spec problems(map) :: [String.t()]
  def problems(sections) do
    prayer_ids = Enum.map(sections["prayers"], & &1["id"])
    chant_ids = Enum.map(Library.sections(:chant_library)["chants"], & &1["id"])

    Enum.uniq(
      Check.prayer_book_errors(sections) ++
        Check.novena_chant_errors(sections, chant_ids) ++
        cast_errors(sections) ++
        Check.chant_library_errors(Library.sections(:chant_library), prayer_ids) ++
        Check.true_devotion_errors(Library.sections(:true_devotion), prayer_ids) ++
        Check.carlo_acutis_errors(Library.sections(:carlo_acutis), prayer_ids) ++
        Check.marian_library_errors(Library.sections(:marian_library), prayer_ids) ++
        for(
          id <- Content.prayer_ids(),
          id not in prayer_ids,
          do: "the Rosary says the prayer #{id}, so the book must have it"
        )
    )
  end

  defp cast_errors(sections) do
    case cast(sections) do
      {:ok, _served} -> []
      {:error, messages} -> messages
    end
  end

  defp cast(sections) do
    cast = for {name, items} <- sections, do: {name, Section.cast(:prayer_book, name, items)}

    case for({_name, {:error, message}} <- cast, do: message) do
      [] -> {:ok, Map.new(cast, fn {name, {:ok, served}} -> {name, served} end)}
      messages -> {:error, messages}
    end
  end

  @doc """
  Brings the shipped book into the database, so that it can be edited:
  every entry a row, with the file's own version and date, so no app fetches
  a word it already has. All of it or none, and only once:
  `{:error, :already_open}` afterwards, whatever the file says by then.

  What was written is read back and must be the file's book exactly, or
  nothing is kept.
  """
  @spec open(keyword) :: {:ok, map} | {:error, term}
  def open(opts \\ []) do
    if open?(opts) do
      {:error, :already_open}
    else
      with {:ok, answer} <-
             Ash.transact([LibraryEdition | Enum.map(@sections, &elem(&1, 1))], fn ->
               fill(shipped(), opts)
             end),
           do: answer
    end
  end

  defp fill(%{sections: sections, version: version, updated_at: updated_at}, opts) do
    LibraryEdition
    |> Ash.Changeset.for_create(
      :open,
      %{document: "prayer_book", version: version, updated_at: updated_at},
      opts
    )
    |> Ash.create!()

    for {name, resource, _type, key} <- @sections,
        {entry, position} <- Enum.with_index(sections[name], 1) do
      accepted = resource |> Ash.Resource.Info.action(:bring_in) |> Map.fetch!(:accept)

      params =
        entry
        |> Map.put("key", entry[to_string(key)])
        |> Map.put("position", position)
        |> Map.take(Enum.map(accepted, &to_string/1))

      resource |> Ash.Changeset.for_create(:bring_in, params, opts) |> Ash.create!()
    end

    case version(read(opts)) do
      ^version -> {:ok, Map.new(sections, fn {name, items} -> {name, length(items)} end)}
      other -> raise "the Prayer Book read back as #{other}, not #{version}: nothing was kept"
    end
  end
end
