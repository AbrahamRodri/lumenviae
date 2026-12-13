defmodule LumenViae.Rosary.PrayerBook.Current do
  @moduledoc """
  Answers a `LumenViae.Rosary.PrayerBook` read with the one document there
  is, as `LumenViae.Rosary.Library.Current` does for the other library
  documents, and in the language the read asked for (`lang`).

  In English the version and date are the book's own
  (`LumenViae.Rosary.PrayerBook.Book`). In Spanish the translations are
  folded into the version and their date into the date, so a Spanish word
  changed moves both.
  """
  use Ash.Resource.Preparation

  alias Ash.DataLayer.Simple
  alias LumenViae.Rosary.Content
  alias LumenViae.Rosary.PrayerBook.Book
  alias LumenViae.Rosary.PrayerBook.Spanish

  @impl true
  def prepare(query, _opts, _context) do
    lang = query |> Ash.Query.get_argument(:lang) |> Content.language()
    book = Book.current()

    record =
      query.resource
      |> struct(lang |> stamp(book) |> Map.merge(%{id: "current", lang: lang}))
      |> Ash.Resource.put_metadata(:book, book)

    Simple.set_data(query, [record])
  end

  @doc "The document's `version` and `updated_at` in a language."
  @spec stamp(String.t(), Book.t()) :: %{version: String.t(), updated_at: DateTime.t()}
  def stamp(lang, book \\ Book.current())

  def stamp("es", %{version: version, updated_at: updated_at, served: served}) do
    %{
      version:
        Content.version(%{
          "book" => version,
          "translations" => Spanish.prayers(served["prayers"]),
          "novena_translations" => Spanish.novenas(served["novenas"]),
          "chapter_translations" => Spanish.chapters(served["chapters"])
        }),
      updated_at: Enum.max([updated_at, Book.spanish_updated_at()], DateTime)
    }
  end

  def stamp(_lang, book), do: Map.take(book, [:version, :updated_at])
end
