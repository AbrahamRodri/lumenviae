defmodule LumenViae.Rosary.PaintingSubjects do
  @moduledoc """
  What the apps show with a painting of the library: every prayer, topic,
  order of prayer, hour of the office, novena, antiphon of Our Lady, chant,
  group of chants, mystery and category, each named `<kind>:<id>`.

  A value module, read by `LumenViae.Rosary.PaintingAssignment` to refuse a
  subject no app has, and by the console to offer them by name. The ids are
  the ones the APIs serve: a topic's is its chapter's in the Prayer Book, an
  antiphon's its prayer's, an hour's the office's (`matutinum`).
  """
  alias LumenViae.Rosary.Categories
  alias LumenViae.Rosary.Library
  alias LumenViae.Rosary.PrayerBook.Book

  @kinds [
    {"prayer", "Prayer"},
    {"topic", "Prayer topic"},
    {"order", "Order of prayer"},
    {"hour", "Hour of the office"},
    {"novena", "Novena"},
    {"antiphon", "Antiphon of Our Lady"},
    {"chant", "Chant"},
    {"chant_group", "Group of chants"},
    {"mystery", "Mystery"},
    {"category", "Mystery category"}
  ]

  @hours [
    {"matutinum", "Matins"},
    {"laudes", "Lauds"},
    {"prima", "Prime"},
    {"tertia", "Terce"},
    {"sexta", "Sext"},
    {"nona", "None"},
    {"vesperae", "Vespers"},
    {"completorium", "Compline"}
  ]

  @doc "The kinds of subject, in the order the console offers them."
  @spec kinds() :: [String.t()]
  def kinds, do: Enum.map(@kinds, &elem(&1, 0))

  @doc "A kind as the console names it: `Prayer topic`."
  @spec kind_label(String.t()) :: String.t()
  def kind_label(kind) do
    case List.keyfind(@kinds, kind, 0) do
      {^kind, label} -> label
      nil -> kind
    end
  end

  @doc "Every subject, as `{subject, label}`, kind by kind."
  @spec all() :: [{String.t(), String.t()}]
  def all do
    for kind <- kinds(), {id, label} <- entries(kind), do: {"#{kind}:#{id}", label}
  end

  @doc "Every subject's `label/1`, for a page that names many."
  @spec labels() :: %{String.t() => String.t()}
  def labels do
    for {subject, title} <- all(),
        into: %{},
        do: {subject, "#{subject |> String.split(":") |> hd() |> kind_label()}: #{title}"}
  end

  @doc "Whether the apps show `subject`."
  @spec known?(term) :: boolean
  def known?(subject), do: is_binary(subject) and title(subject) != nil

  @doc """
  A subject in words, its kind first: `Prayer topic: Confession`. A subject
  the apps no longer show is given as it is stored.

      iex> LumenViae.Rosary.PaintingSubjects.label("hour:laudes")
      "Hour of the office: Lauds"
  """
  @spec label(String.t()) :: String.t()
  def label(subject) do
    case title(subject) do
      nil -> subject
      title -> "#{subject |> String.split(":") |> hd() |> kind_label()}: #{title}"
    end
  end

  defp title(subject) do
    with [kind, id] <- String.split(subject, ":", parts: 2),
         {^id, title} <- List.keyfind(entries(kind), id, 0) do
      title
    else
      _unknown -> nil
    end
  end

  defp entries("prayer"), do: titled(:prayer_book, "prayers", "id", "title")
  defp entries("topic"), do: titled(:prayer_book, "chapters", "id", "topic")
  defp entries("order"), do: titled(:prayer_book, "orders", "id", "title")
  defp entries("novena"), do: titled(:prayer_book, "novenas", "id", "title")

  defp entries("antiphon"),
    do: titled(:prayer_book, "marian_antiphons", "prayer_id", "latin_title")

  defp entries("chant"), do: titled(:chant_library, "chants", "id", "latin_title")
  defp entries("chant_group"), do: titled(:chant_library, "groups", "id", "title")
  defp entries("hour"), do: @hours
  defp entries("category"), do: Enum.map(Categories.slugs(), &{&1, Categories.name(&1)})

  defp entries("mystery") do
    for slug <- Categories.slugs(), order <- 1..Categories.mystery_count(slug) do
      {"#{slug}_#{order}", "#{Categories.name(slug)} #{order}"}
    end
  end

  defp entries(_unknown), do: []

  defp titled(document, section, id, title) do
    for entry <- sections(document)[section], do: {entry[id], entry[title]}
  end

  defp sections(:prayer_book), do: Book.current().sections
  defp sections(document), do: Library.sections(document)
end
