defmodule LumenViae.Rosary.BookEntry.KeepsTheBook do
  @moduledoc """
  A write to any entry of the Prayer Book must leave a book the apps can
  print: after it, inside its transaction, the whole book is read back and
  held to `LumenViae.Rosary.PrayerBook.Book.problems/1`, the checks the
  shipped file is held to when it compiles. A problem refuses the write, in
  the checks' own words, and the write is undone. A book that passes has
  its new version and date recorded on its edition.

  The edition's row is locked first, so two admins' writes are checked one
  after the other, each against the other's result. A record changed since
  it was read is refused: writing it back would undo the other admin's edit.

  Two actions skip it: `:bring_in`, which fills an empty book a row at a time
  (`PrayerBook.Book.open/1` checks the result), and a prayer's
  `:follow_novena`, run inside the novena's own write.
  """
  use Ash.Resource.Change

  alias Ash.Error.Changes.InvalidChanges
  alias LumenViae.Rosary.BookEntry.OwnWritesOnly
  alias LumenViae.Rosary.Library.Section
  alias LumenViae.Rosary.LibraryEdition
  alias LumenViae.Rosary.PrayerBook.Book

  @unchecked [:bring_in, :follow_novena]

  @impl true
  def change(%{action: %{name: name}} = changeset, _opts, _context) when name in @unchecked,
    do: changeset

  def change(changeset, _opts, context) do
    opts = Ash.Context.to_opts(context)

    changeset
    |> Ash.Changeset.before_action(&lock(&1, opts), prepend?: true)
    |> Ash.Changeset.after_action(fn changeset, record ->
      book = Book.read(opts)

      with [] <- Book.problems(book),
           {:ok, _edition} <- record_edition(changeset.context.book_edition, book, opts) do
        {:ok, record}
      else
        {:error, error} -> {:error, error}
        problems -> {:error, Enum.map(problems, &problem/1)}
      end
    end)
  end

  defp lock(changeset, opts) do
    case LibraryEdition
         |> Ash.Query.for_read(:for_document, %{document: "prayer_book"}, opts)
         |> Ash.Query.lock(:for_update)
         |> Ash.read_one(opts) do
      {:ok, nil} ->
        Ash.Changeset.add_error(
          changeset,
          problem("The Prayer Book is not in the database yet. Bring it in first.")
        )

      {:ok, edition} ->
        changeset
        |> Ash.Changeset.set_context(%{book_edition: edition})
        |> refuse_stale(opts)

      {:error, error} ->
        Ash.Changeset.add_error(changeset, error)
    end
  end

  defp refuse_stale(%{action_type: :update, data: data} = changeset, opts) do
    case Ash.get(changeset.resource, data.id, opts) do
      {:ok, stored} ->
        if words(stored) == words(data),
          do: changeset,
          else:
            Ash.Changeset.add_error(
              changeset,
              problem("It was changed since you opened it. Open it again, then make your change.")
            )

      {:error, error} ->
        Ash.Changeset.add_error(changeset, error)
    end
  end

  defp refuse_stale(changeset, _opts), do: changeset

  defp words(%resource{} = entry) do
    fields = for %{name: name} <- Ash.Resource.Info.attributes(resource), do: name
    entry |> Map.take(fields -- [:inserted_at, :updated_at]) |> Map.new(&plain/1)
  end

  defp plain({field, value}), do: {field, Section.plain(value)}

  # Of the whole book rather than one field, so a form shows it on its own.
  defp problem(message), do: InvalidChanges.exception(fields: [:base], message: message)

  # A save that changed no word leaves the version and the date alone, so no
  # device fetches the book again for it.
  defp record_edition(edition, book, opts) do
    case Book.version(book) do
      version when version == edition.version ->
        {:ok, edition}

      version ->
        edition
        |> OwnWritesOnly.changeset()
        |> Ash.Changeset.for_update(:revise, %{version: version}, opts)
        |> Ash.update()
    end
  end
end
