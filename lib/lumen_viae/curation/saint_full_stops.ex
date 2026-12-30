defmodule LumenViae.Curation.SaintFullStops do
  @moduledoc """
  Writes "St." with its full stop in the Prayer Book's own words: "St
  Joseph" becomes "St. Joseph" in every title, name, note, origin, credit
  and detail an entry carries. Once, for the book already in the database;
  its file (`priv/library/prayer_book.json`) has them since 22 December
  2026, and fills a new database that way.

  A prayer's own text is never touched: not a prayer's English or Latin,
  not the words of a novena's part. "Fr Ambrose St John" keeps his surname
  as he wrote it.

  Each entry is changed through its own update action, as an admin's edit
  in the console is, so the book is checked after every write, its version
  and date move, and the entry's history names the change.

  `run/1` takes `dry_run: true`, which changes nothing, and `:actor` or
  `:authorize?`. It returns one result per entry that has a line to change:
  `%{entry:, lines: [{field, old, new}], result: :dry_run | :ok | {:error,
  message}}`. A second run finds nothing left.

  One thing it leaves: a novena's picture credit (`art.credit`), which no
  update action accepts. `left/1` lists those, to change by hand.
  """

  alias LumenViae.AshOpts
  alias LumenViae.Rosary

  @saint ~r/(?<!Ambrose )\bSt (?=\p{Lu})/u

  # The fields that are the book's own words, by kind of entry. A list
  # field holds entries of its own (a topic's sections, a novena's days),
  # each read for its `title` and its `parts`.
  @own [
    {"prayer", :list_book_prayers!, :update_book_prayer,
     [:title, :list_title, :english_name, :note, :origin, :short_credit]},
    {"topic", :list_book_chapters!, :update_book_chapter, [:title, :topic, :note, :sections]},
    {"order", :list_book_orders!, :update_book_order,
     [:title, :occasion, :detail, :in_eastertide]},
    {"song to Mary", :list_book_antiphons!, :update_book_antiphon, [:title, :season]},
    {"novena", :list_book_novenas!, :update_book_novena,
     [:title, :list_title, :detail, :note, :origin, :days]}
  ]

  @type result :: %{
          entry: String.t(),
          lines: [{String.t(), String.t(), String.t()}],
          result: :dry_run | :ok | {:error, String.t()}
        }

  @doc "The same text with every \"St Name\" written \"St. Name\"."
  @spec stop(String.t()) :: String.t()
  def stop(text) when is_binary(text), do: Regex.replace(@saint, text, "St. ")

  @doc "Changes every entry that has a line to change, or with `dry_run: true` lists them."
  @spec run(keyword) :: [result]
  def run(opts \\ []) do
    ash_opts = AshOpts.take(opts)

    for {kind, list, update, fields} <- @own,
        entry <- apply(Rosary, list, [ash_opts]),
        lines = lines(entry, fields),
        lines != [] do
      %{
        entry: "#{kind} #{entry.key}",
        lines: lines,
        result: write(entry, update, fields, opts[:dry_run], ash_opts)
      }
    end
  end

  @doc "The picture credits `run/1` cannot change, as `{entry, credit}`."
  @spec left(keyword) :: [{String.t(), String.t()}]
  def left(opts \\ []) do
    for novena <- Rosary.list_book_novenas!(AshOpts.take(opts)),
        credit = novena.art && novena.art.credit,
        is_binary(credit) and stop(credit) != credit,
        do: {"novena #{novena.key}", credit}
  end

  defp write(_entry, _update, _fields, true, _ash_opts), do: :dry_run

  defp write(entry, update, fields, _dry_run, ash_opts) do
    changed =
      for field <- fields,
          old = Map.get(entry, field),
          new = stopped(old),
          new != old,
          into: %{},
          do: {field, new}

    case apply(Rosary, update, [entry, changed, ash_opts]) do
      {:ok, _entry} -> :ok
      {:error, error} -> {:error, Rosary.error_summary(error)}
    end
  end

  # The lines that change, each named by where it stands
  # ("days.3.parts.1.title").
  defp lines(entry, fields) do
    for field <- fields,
        {path, old} <- texts(Map.get(entry, field), to_string(field)),
        new = stop(old),
        new != old,
        do: {path, old, new}
  end

  defp texts(text, path) when is_binary(text), do: [{path, text}]

  defp texts(list, path) when is_list(list) do
    list
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {item, index} -> texts(item, "#{path}.#{index}") end)
  end

  defp texts(%{} = held, path) do
    texts(Map.get(held, :title), "#{path}.title") ++ texts(Map.get(held, :parts), "#{path}.parts")
  end

  defp texts(_other, _path), do: []

  defp stopped(text) when is_binary(text), do: stop(text)
  defp stopped(list) when is_list(list), do: Enum.map(list, &stopped/1)

  defp stopped(%{} = held) do
    Enum.reduce([:title, :parts], held, fn key, held ->
      case held do
        %{^key => value} when not is_nil(value) -> Map.put(held, key, stopped(value))
        _without -> held
      end
    end)
  end

  defp stopped(other), do: other
end
