defmodule LumenViae.Rosary.Types.ChantScorePart do
  @moduledoc """
  One page of a chant's sheet music: a public file named by its checksum,
  a packed drawing the app renders (`.lvscore`).
  """
  use Ash.TypedStruct

  typed_struct do
    field :file, :string,
      allow_nil?: false,
      description:
        "The score's name (`chant-salve-regina-simple`). Chants share some (`chant-vers-alt-ora-pro-nobis`)."

    field :caption, :string, allow_nil?: false, description: "What the page holds."

    field :aspect_ratio, :float,
      allow_nil?: false,
      description: "Width over height, to lay out the page before it is drawn."

    field :system_ends, {:array, :float},
      allow_nil?: false,
      default: [],
      constraints: [nil_items?: false],
      description:
        "Where each row of the page ends (a staff with its words, or a row of words alone), from top to bottom, as a fraction of the page's height: the first row begins at 0, each next one where the row before it ended, and the last ends at 1. Empty when the page's rows have not been measured."

    field :url, :string,
      allow_nil?: false,
      description:
        "A public, unsigned URL that never changes what it serves: a new drawing is a new URL. Cache by it."

    field :bytes, :integer, allow_nil?: false, description: "The file's size."

    field :sha256, :string,
      allow_nil?: false,
      description: "The file's SHA-256, lowercase hex, to check a download against."
  end

  use AshGraphql.Type

  @impl true
  def graphql_type(_), do: :chant_score_part
end
