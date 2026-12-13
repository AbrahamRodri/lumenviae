defmodule Mix.Tasks.LumenViae.OpenPrayerBook do
  @shortdoc "Brings the Prayer Book into the database"

  @moduledoc """
  Fills the Prayer Book's tables from `priv/library/prayer_book.json`, so
  that it is edited in the console.

      mix lumen_viae.open_prayer_book

  Once for each database: afterwards it says so and changes nothing. What
  was written is read back and must be the file's book word for word, or
  nothing is kept. The console's Prayer Book page has the same as a button,
  and a release `LumenViae.Release.open_prayer_book/0`.
  """

  use Mix.Task

  alias LumenViae.Rosary

  @impl Mix.Task
  def run([]) do
    Mix.Task.run("app.start")

    # An operator's shell already holds the database.
    case Rosary.open_prayer_book(authorize?: false) do
      {:ok, counts} ->
        for {section, count} <- counts, do: Mix.shell().info("#{section}: #{count}")

      {:error, :already_open} ->
        Mix.shell().info("The Prayer Book is already in this database.")
    end
  end

  def run(_args), do: Mix.raise("mix lumen_viae.open_prayer_book takes no arguments")
end
