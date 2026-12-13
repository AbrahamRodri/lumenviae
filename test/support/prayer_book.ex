defmodule LumenViae.Test.PrayerBook do
  @moduledoc """
  The Prayer Book brought in, for a test that edits it rather than tests the
  bringing in.

  `LumenViae.Rosary.open_prayer_book/1` writes some four hundred rows
  through their actions (every entry, its first version and the two
  editions), about half a second each time. The first test of a run to ask
  brings the book in exactly so and keeps a copy of every row it wrote;
  every later test gets the same rows written back in one insert per table,
  ids and version history included, so it starts from the very book the
  action makes. The tests of bringing the book in
  (`LumenViae.Rosary.BookTest`, "bringing the book in") call the action
  themselves and never this.

  The rows have fixed keys, so call this only from a module in the
  `:prayer_book` group, whose modules never run at the same time.
  """

  alias LumenViae.Repo
  alias LumenViae.Rosary
  alias LumenViae.Test.Admins

  # Written in this order: a version row points at its entry's id.
  @tables ~w(library_editions book_prayers book_chapters book_orders book_antiphons
             book_novenas book_prayers_versions book_chapters_versions book_orders_versions
             book_antiphons_versions book_novenas_versions)

  @doc "Brings the book in, as the console's button does, and returns `:ok`."
  def open! do
    case :persistent_term.get(__MODULE__, nil) do
      nil ->
        {:ok, _counts} = Rosary.open_prayer_book(actor: Admins.admin())
        :persistent_term.put(__MODULE__, Enum.map(@tables, &{&1, rows(&1)}))

      tables ->
        for {table, rows} <- tables, chunk <- Enum.chunk_every(rows, 100) do
          Repo.insert_all(table, chunk)
        end
    end

    true = Rosary.prayer_book_open?()
    :ok
  end

  defp rows(table) do
    %{columns: columns, rows: rows} = Repo.query!(~s(SELECT * FROM "#{table}"))
    columns = Enum.map(columns, &String.to_atom/1)
    Enum.map(rows, &Map.new(Enum.zip(columns, &1)))
  end
end
