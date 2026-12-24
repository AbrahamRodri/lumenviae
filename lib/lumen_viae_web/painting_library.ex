defmodule LumenViaeWeb.PaintingLibrary do
  @moduledoc """
  The console's painting library as the public website draws it.

  The website carries its own copy of each of the apps' paintings in
  `priv/static/images/paintings` (`LumenViaeWeb.Components.MysteryPainting`),
  and its pages name the painting for each place in code. The console can
  give a painting a new picture under the same name, or hang another
  painting over a prayer, topic, order, chant, mystery or category
  (`Rosary.list_library_paintings!/1`, the same rows `GET /api/v2/paintings`
  serves). This module is how the website follows both, as the iOS app
  does (`PaintingLibrary.swift` there):

    * `replaced/1` is the served painting for a name when its picture is
      not the one the website carries: a painting the website has no copy
      of, or one whose stored file's digest differs from the copy's.
      `priv/static/images/paintings/app_digests.json` holds each copy's
      digest, the first sixteen hex digits of its SHA-256, which is how the
      server names the same file.
    * `assigned/1` is the painting a subject (`"prayer:sub_tuum"`) is
      hung with in the console, with its focal point there, when that
      painting is served.

  The library is read once a minute at most on each machine, and held in
  an ETS table this process owns, so a page that draws forty paintings
  reads the database at most once. A read that fails leaves the website
  on its own copies. In the test suite (`:painting_library_ttl_ms` 0) it
  is held only by the process that read it, so one test's rows never
  reach another.
  """
  use GenServer

  require Logger

  alias LumenViae.Rosary
  alias LumenViae.Rosary.Artwork

  @table __MODULE__

  @digests Path.expand("../../priv/static/images/paintings/app_digests.json", __DIR__)
  @external_resource @digests
  @app_digests @digests |> File.read!() |> Jason.decode!() |> Map.fetch!("digests")

  @doc false
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts) do
    :ets.new(@table, [:set, :public, :named_table, read_concurrency: true])
    {:ok, nil}
  end

  @doc """
  The served painting record for `name` where its picture is newer than
  the website's copy (or the website has none), else nil.
  """
  @spec replaced(String.t() | nil) :: map | nil
  def replaced(nil), do: nil
  def replaced(name) when is_binary(name), do: fetch({:replaced, name})

  @doc """
  Every served painting whose picture is newer than the website's copy, or
  that the website has no copy of, by name.
  """
  @spec replacements() :: %{String.t() => map}
  def replacements, do: fetch(:replacements) || %{}

  @doc """
  The served painting a subject is hung with in the console, as
  `{painting name, focal x, focal y}` (the assignment's focal point, else
  the painting's own), or nil.
  """
  @spec assigned(String.t()) :: {String.t(), float, float} | nil
  def assigned(subject) when is_binary(subject), do: fetch({:assigned, subject})

  @doc "The digest of the website's own copy of a painting, or nil."
  @spec app_digest(String.t()) :: String.t() | nil
  def app_digest(name), do: @app_digests[name]

  @doc "Forgets what was read, so the next call reads the library again."
  def reset do
    Process.delete(__MODULE__)
    :ets.delete(@table, :read_at)
    :ok
  rescue
    ArgumentError -> :ok
  end

  # One entry of the library. Each is its own row of the table, so a page
  # drawing forty paintings copies forty small terms, never the library.
  defp fetch(key) do
    case Application.get_env(:lumen_viae, :painting_library_ttl_ms, 60_000) do
      0 ->
        # Held for the calling process alone: a test's own process, or a
        # LiveView it starts, never another test's.
        entries =
          with nil <- Process.get(__MODULE__) do
            entries = Map.new(read())
            Process.put(__MODULE__, entries)
            entries
          end

        entries[key]

      ttl ->
        fresh(ttl)
        lookup(key)
    end
  end

  # A stale table is read again by the server alone, so one read at a time
  # writes it, however many pages ask at once; the server checks again
  # before it reads, so the pages queued behind a read do not read again.
  defp fresh(ttl) do
    unless current?(ttl), do: GenServer.call(__MODULE__, {:refresh, ttl}, 15_000)
    :ok
  catch
    :exit, _ -> :ok
  end

  defp current?(ttl) do
    case lookup(:read_at) do
      read_at when is_integer(read_at) -> System.monotonic_time(:millisecond) - read_at < ttl
      _ -> false
    end
  end

  @impl true
  def handle_call({:refresh, ttl}, _from, state) do
    unless current?(ttl), do: refresh()
    {:reply, :ok, state}
  end

  defp refresh do
    now = System.monotonic_time(:millisecond)
    entries = read()
    keep = MapSet.new(entries, &elem(&1, 0))
    :ets.insert(@table, entries)

    # Whatever the library no longer holds goes, after the new rows are
    # in, so a page drawn meanwhile never finds a gap.
    for {key, _value} <- :ets.tab2list(@table),
        key != :read_at and not MapSet.member?(keep, key),
        do: :ets.delete(@table, key)

    :ets.insert(@table, {:read_at, now})
  end

  defp lookup(key) do
    case :ets.lookup(@table, key) do
      [{^key, value}] -> value
      [] -> nil
    end
  rescue
    ArgumentError -> nil
  end

  # A painting's stored file is `paintings/<name>/<digest>.jpg`.
  defp newer?(%{name: name, image_key: key}) do
    digest = key |> Path.basename() |> Path.rootname()
    digest != @app_digests[name]
  end

  # The public's read, as the table's rows: only published paintings are
  # drawn, and an assignment counts only while its painting is published.
  defp read do
    published =
      [load: [:assignments]]
      |> Rosary.list_library_paintings!()
      |> Enum.filter(&Artwork.publishable?/1)

    replacements =
      for painting <- published, newer?(painting), into: %{} do
        {painting.name, %{painting | assignments: []}}
      end

    # An assignment counts only where the website can draw its painting:
    # a newer picture it serves, or the website's own copy.
    assigned =
      for painting <- published,
          Map.has_key?(replacements, painting.name) or
            LumenViaeWeb.Components.MysteryPainting.for_name(painting.name) != nil,
          assignment <- painting.assignments do
        {{:assigned, assignment.subject},
         {painting.name, assignment.focal_x || painting.image_focal_x || 0.5,
          assignment.focal_y || painting.image_focal_y || 0.5}}
      end

    [{:replacements, replacements}] ++
      Enum.map(replacements, fn {name, painting} -> {{:replaced, name}, painting} end) ++ assigned
  rescue
    error ->
      Logger.warning(
        "Painting library unreadable, drawing the website's copies: " <> Exception.message(error)
      )

      []
  end
end
