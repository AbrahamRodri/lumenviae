defmodule LumenViae.Rosary.Types.PaintedSubject do
  @moduledoc """
  What a painting of the library is shown with, as `GET /api/v2/paintings`
  serves it (`LumenViae.Rosary.PaintingAssignment`).
  """
  use Ash.TypedStruct

  typed_struct do
    field :subject, :string,
      allow_nil?: false,
      description:
        "What is shown with the painting, as `<kind>:<id>`. The kinds: `prayer`, `topic` (a chapter's id), `order`, `novena` and `antiphon` (its prayer's id) of the Prayer Book, `chant` and `chant_group` of the Chant Library, `hour` of the office (`laudes`), `mystery` (`joyful_1`) and `category` (`joyful`). Ignore a kind you do not know."

    field :painting, :string,
      allow_nil?: false,
      description: "The painting's `name`, always one of `paintings`."

    field :focal_x, :float,
      description:
        "Where to centre the crop in this place, 0 to 1 across. Null with `focal_y`: use the painting's own focal point."

    field :focal_y, :float, description: "The same, 0 to 1 down the canvas."

    field :caption, :string,
      description: "What to call the painting in this place. Null: its own title."
  end

  use AshGraphql.Type

  @impl true
  def graphql_type(_), do: :painted_subject
end
