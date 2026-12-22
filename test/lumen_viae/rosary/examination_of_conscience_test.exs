defmodule LumenViae.Rosary.ExaminationOfConscienceTest do
  @moduledoc """
  The examination of conscience: the shape the apps cut it into steps by,
  the same in both languages, and the migration that puts the 1925 words in
  a book already in the database.
  """
  use LumenViae.DataCase, async: false

  alias LumenViae.Repo
  alias LumenViae.Rosary.Library
  alias LumenViae.Rosary.PrayerBook.Spanish

  @id "examination_of_conscience"
  @version 20_261_222_040_000
  @path "priv/repo/migrations/20261222040000_print_the_1925_examination_of_conscience.exs"

  # The questions under each of the eleven headings, as the book prints them
  @questions [5, 13, 4, 3, 4, 6, 3, 7, 2, 6, 9]

  defp english, do: Enum.find(Library.served(:prayer_book, "prayers"), &(&1.id == @id))

  defp parts(text) do
    [_opening | parts] = String.split(text, "\n\n")
    for part <- parts, do: String.split(part, "\n")
  end

  test "each language is an opening, then the same headings with the same number of questions" do
    spanish = Enum.find(Spanish.prayers(), &(&1.id == @id))

    for text <- [english().english, spanish.text] do
      assert Enum.map(parts(text), &(length(&1) - 1)) == @questions

      for [heading | questions] <- parts(text) do
        assert heading =~ ~r/^\[[^\[\]]+\]$/
        assert Enum.all?(questions, &String.ends_with?(&1, "?"))
      end
    end
  end

  test "it credits the book it is printed from" do
    assert english().origin_credit
    assert english().origin =~ "P. J. Kenedy & Sons, 1925"
  end

  defp migrate(direction) do
    module = LumenViae.Repo.Migrations.PrintThe1925ExaminationOfConscience
    unless Code.ensure_loaded?(module), do: Code.compile_file(@path)

    Ecto.Migration.Runner.run(
      Repo,
      Repo.config(),
      @version,
      module,
      :forward,
      direction,
      direction,
      log: false
    )
  end

  defp row do
    %{rows: [row]} =
      Repo.query!(
        "SELECT english, origin, origin_credit, short_credit FROM book_prayers WHERE key = $1",
        [@id]
      )

    row
  end

  defp insert(english, origin, credit, short_credit) do
    Repo.query!("DELETE FROM book_prayers WHERE key = $1", [@id])

    Repo.query!(
      """
      INSERT INTO book_prayers (title, english, origin, origin_credit, short_credit, key, position)
      VALUES ('Examination of Conscience', $1, $2, $3, $4, $5, 59000)
      """,
      [english, origin, credit, short_credit, @id]
    )
  end

  # The version the apps ask for: the book is fetched again only when it moves
  defp edition do
    %{rows: rows} =
      Repo.query!("SELECT version FROM library_editions WHERE document = 'prayer_book'")

    rows
  end

  test "the migration puts the file's words in the database, and down takes them back" do
    book = english()
    insert(book.english, book.origin, true, book.short_credit)

    Repo.query!("""
    INSERT INTO library_editions (document, version, updated_at)
    VALUES ('prayer_book', 'before', '2026-12-22 00:00:00')
    ON CONFLICT (document) DO UPDATE SET version = 'before'
    """)

    migrate(:down)
    [old, "After the Ten Commandments", false, nil] = row()
    assert old =~ "[I. I am the Lord thy God;"

    migrate(:up)
    assert row() == [book.english, book.origin, true, book.short_credit]
    assert edition() == [["examination-1925-20261222"]]
  end

  test "the migration leaves words edited since alone" do
    insert("Edited in the console.", "Here", false, nil)
    before = edition()
    migrate(:up)
    assert edition() == before
    assert row() == ["Edited in the console.", "Here", false, nil]
  end
end
