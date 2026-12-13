defmodule LumenViae.Rosary.BookNovena.RewordPart do
  @moduledoc """
  Gives every part with one id the same new words. Words said every day keep
  one id on every day, so they are changed once for all of them.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    %{part_id: id, text: text} = changeset.arguments

    given =
      for field <- [:title, :source],
          {:ok, value} <- [Ash.Changeset.fetch_argument(changeset, field)],
          into: %{text: text},
          do: {field, value}

    days = changeset.data.days

    if Enum.any?(days, fn day -> Enum.any?(day.parts, &(&1.id == id)) end) do
      Ash.Changeset.force_change_attribute(
        changeset,
        :days,
        for day <- days do
          %{day | parts: Enum.map(day.parts, &if(&1.id == id, do: struct(&1, given), else: &1))}
        end
      )
    else
      Ash.Changeset.add_error(changeset, field: :part_id, message: "is not one of the novena's")
    end
  end
end
