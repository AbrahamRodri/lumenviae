defmodule LumenViae.Rosary.PaintingLibrary.Section do
  @moduledoc """
  The sections of `LumenViae.Rosary.PaintingLibrary`, read from the
  database as the caller. `rows/1` is what both the sections and the
  document's version are made from (`PaintingLibrary.Current`).
  """
  use Ash.Resource.Calculation

  alias LumenViae.Rosary.Artwork
  alias LumenViae.Rosary.Artwork.Published
  alias LumenViae.Rosary.Painting
  alias LumenViae.Rosary.PaintingAssignment
  alias LumenViae.Rosary.Types

  @impl true
  def calculate(records, [section: section], context) do
    served = context |> Ash.Context.to_opts() |> rows() |> served()
    Enum.map(records, fn _document -> Map.fetch!(served, section) end)
  end

  @doc "Every painting and assignment, published or not."
  @spec rows(keyword) :: %{
          paintings: [Ash.Resource.record()],
          assignments: [Ash.Resource.record()]
        }
  def rows(opts) do
    %{
      paintings: Painting |> Ash.Query.for_read(:by_name, %{}, opts) |> Ash.read!(),
      assignments: PaintingAssignment |> Ash.Query.for_read(:by_subject, %{}, opts) |> Ash.read!()
    }
  end

  @doc "The two sections as the APIs serve them."
  @spec served(map) :: %{
          paintings: [Types.LibraryPainting.t()],
          assignments: [Types.PaintedSubject.t()]
        }
  def served(%{paintings: paintings, assignments: assignments}) do
    published = Enum.filter(paintings, &Artwork.publishable?/1)
    names = MapSet.new(published, & &1.name)

    %{
      paintings:
        Enum.map(published, &%Types.LibraryPainting{name: &1.name, artwork: Published.shape(&1)}),
      assignments:
        for assignment <- assignments, MapSet.member?(names, assignment.painting_name) do
          %Types.PaintedSubject{
            subject: assignment.subject,
            painting: assignment.painting_name,
            focal_x: assignment.focal_x,
            focal_y: assignment.focal_y,
            caption: assignment.caption
          }
        end
    }
  end
end
