defmodule LumenViae.Rosary.Types.SpiritualBookTitle do
  @moduledoc """
  One chapter whose printed title a book corrects: a misprint in the
  edition's own text (the Glories of Mary's "Hast the Hope of Sinners").
  """
  use Ash.TypedStruct

  typed_struct do
    field :chapter, :integer, allow_nil?: false, description: "The chapter, by index from 0."
    field :title, :string, allow_nil?: false, description: "The title shown instead."
  end

  use AshGraphql.Type

  @impl true
  def graphql_type(_), do: :spiritual_book_title
end
