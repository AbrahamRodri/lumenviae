defmodule LumenViae.Rosary.BookChapter.Arrange do
  @moduledoc """
  Moves a prayer to the end of one of a topic's sub-headings, or, with no
  sub-heading named, out of the topic. A sub-heading left with no prayers
  goes with its last one.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    prayer = Ash.Changeset.get_argument(changeset, :prayer_id)
    title = Ash.Changeset.get_argument(changeset, :section)
    sections = changeset.data.sections

    if title && title not in Enum.map(sections, & &1.title) do
      Ash.Changeset.add_error(changeset, field: :section, message: "is not one of the topic's")
    else
      Ash.Changeset.force_change_attribute(
        changeset,
        :sections,
        sections |> Enum.map(&place(&1, prayer, title)) |> Enum.reject(&(&1.prayer_ids == []))
      )
    end
  end

  defp place(section, prayer, title) do
    others = List.delete(section.prayer_ids, prayer)
    %{section | prayer_ids: if(section.title == title, do: others ++ [prayer], else: others)}
  end
end
