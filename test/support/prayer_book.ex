defmodule LumenViae.Test.PrayerBook do
  @moduledoc """
  The Prayer Book as its tests read it: opened from its file, its entries
  by key, and what the apps are served. The tests are in several modules,
  as every one of them opens the whole book and modules run side by side.

  Each test fills tables of its own (`own_tables/0`). The book's keys are the
  same in every test, and Postgres holds a second writer of a unique key until
  the first one's transaction ends, so in the shared tables these tests waited
  for one another, about 15 seconds of the suite.
  """
  import Phoenix.ConnTest, only: [build_conn: 0]
  import LumenViae.Test.Admins
  import LumenViaeWeb.JsonApiHelpers

  alias LumenViae.Repo
  alias LumenViae.Rosary

  @sections "version,updated_at,prayers,chapters,orders,marian_antiphons,novenas,translations,novena_translations,chapter_translations"

  def body(lang),
    do: build_conn() |> get_v2("/prayer-book?lang=#{lang}&fields[prayer_book]=#{@sections}")

  def document(lang \\ "en"),
    do: lang |> body() |> v2_response(200) |> get_in(["data", "attributes"])

  def entry(section, id), do: Enum.find(document()[section], &(&1["id"] == id))
  def by_key(entries, key), do: Enum.find(entries, &(&1.key == key))
  def prayer(key), do: Rosary.list_book_prayers!(actor: admin()) |> by_key(key)
  def chapter(key), do: Rosary.list_book_chapters!(actor: admin()) |> by_key(key)
  def order(key), do: Rosary.list_book_orders!(actor: admin()) |> by_key(key)
  def novena(key), do: Rosary.list_book_novenas!(actor: admin()) |> by_key(key)

  def refused({:error, error}), do: Rosary.error_summary(error)

  def open(_context) do
    own_tables()
    {:ok, _counts} = Rosary.open_prayer_book(actor: admin())
    :ok
  end

  @tables ~w(library_editions book_prayers book_chapters book_orders book_antiphons book_novenas)

  @doc """
  Empty copies of the book's tables, read and written in place of the real
  ones until the test's transaction is rolled back, and them with it. A setup
  callback, like `open/1`.
  """
  def own_tables(_context \\ %{}) do
    schema = "test_#{System.unique_integer([:positive])}"
    Repo.query!("CREATE SCHEMA #{schema}")

    for table <- @tables do
      Repo.query!(
        "CREATE TABLE #{schema}.#{table} (LIKE public.#{table} INCLUDING ALL EXCLUDING INDEXES)"
      )
    end

    # With their own names: a refused write is known by its index's name
    for [definition] <-
          Repo.query!(
            "SELECT indexdef FROM pg_indexes WHERE schemaname = 'public' AND tablename = ANY($1)",
            [
              @tables
            ]
          ).rows do
      definition |> String.replace(" ON public.", " ON #{schema}.") |> Repo.query!()
    end

    Repo.query!("SET LOCAL search_path TO #{schema}, public")
    :ok
  end
end
