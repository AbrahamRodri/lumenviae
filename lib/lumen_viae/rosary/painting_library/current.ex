defmodule LumenViae.Rosary.PaintingLibrary.Current do
  @moduledoc """
  Answers a `LumenViae.Rosary.PaintingLibrary` read with the one document
  there is, stamped with its version and the moment it last changed.

  The version is made from what the document serves, so it moves for a new
  picture, a corrected credit, a reassignment or a painting taken down, and
  not for an edit to a painting nobody is served. The date is the newest
  row's; an assignment removed leaves no row, so compare the version.
  """
  use Ash.Resource.Preparation

  alias Ash.DataLayer.Simple
  alias LumenViae.Rosary.Content
  alias LumenViae.Rosary.PaintingLibrary
  alias LumenViae.Rosary.PaintingLibrary.Section

  # The date of a library with nothing in it yet.
  @opened ~U[2026-12-12 00:00:00Z]

  @impl true
  def prepare(query, _opts, context) do
    rows = context |> Ash.Context.to_opts() |> Section.rows()

    updated_at =
      (rows.paintings ++ rows.assignments)
      |> Enum.map(& &1.updated_at)
      |> Enum.max(DateTime, fn -> @opened end)

    Simple.set_data(query, [
      struct(PaintingLibrary, %{
        id: "current",
        version: rows |> Section.served() |> plain() |> Content.version(),
        updated_at: updated_at
      })
    ])
  end

  # Typed structs as plain maps, so Content.version/1 can order their keys.
  defp plain(list) when is_list(list), do: Enum.map(list, &plain/1)
  defp plain(struct) when is_struct(struct), do: struct |> Map.from_struct() |> plain()

  defp plain(map) when is_map(map), do: Map.new(map, fn {key, value} -> {key, plain(value)} end)
  defp plain(value), do: value
end
