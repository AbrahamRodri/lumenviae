defmodule LumenViae.Rosary.Types.LibraryPainting do
  @moduledoc """
  One painting of the apps' library, as `GET /api/v2/paintings` serves it:
  the name an app asks for it by, and the picture with its credit.
  """
  use Ash.TypedStruct

  typed_struct do
    field :name, :string,
      allow_nil?: false,
      description:
        "The name an app asks for the painting by (`joyful_annunciation`), which is also the name of the copy the iOS app carries. It never changes; a new picture is a new `artwork.url`."

    field :artwork, LumenViae.Rosary.Types.Artwork,
      allow_nil?: false,
      description:
        "The painting: its public URL, its smaller WebP copies, its size, focal point, description and credit. Each URL never changes what it serves, so cache by it."
  end

  use AshGraphql.Type

  @impl true
  def graphql_type(_), do: :library_painting
end
