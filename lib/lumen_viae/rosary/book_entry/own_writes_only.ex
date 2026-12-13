defmodule LumenViae.Rosary.BookEntry.OwnWritesOnly do
  @moduledoc """
  On an action that is one step of a larger write to the Prayer Book (a twin
  following its novena, the shipped book coming in, the edition's new
  date). Run alone it would leave the book unchecked or its version wrong,
  so it is refused unless the write that runs it has marked it, even for an
  admin in the data browser at `/admin/data`.
  """
  use Ash.Resource.Change

  @impl true
  def change(%{context: %{book_write?: true}} = changeset, _opts, _context), do: changeset

  def change(changeset, _opts, _context) do
    Ash.Changeset.add_error(changeset,
      field: :base,
      message: "is run only as a part of another change to the Prayer Book"
    )
  end

  @doc "A changeset for a step of a larger write."
  @spec changeset(Ash.Resource.t() | Ash.Resource.record()) :: Ash.Changeset.t()
  def changeset(resource_or_record),
    do:
      resource_or_record
      |> Ash.Changeset.new()
      |> Ash.Changeset.set_context(%{book_write?: true})
end
