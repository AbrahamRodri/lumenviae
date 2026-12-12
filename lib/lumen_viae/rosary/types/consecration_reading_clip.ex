defmodule LumenViae.Rosary.Types.ConsecrationReadingClip do
  @moduledoc """
  One reading of the 33-day Consecration, read aloud: `day` is the day's
  `number` and `order` the reading's `order` within it, as
  `GET /api/v2/consecration` numbers them. `file` is the recording's name
  in S3, the device's cache key, and changes exactly when the recording
  does (a reworded reading is a new file).
  """
  use Ash.TypedStruct

  typed_struct do
    field :day, :integer, allow_nil?: false
    field :order, :integer, allow_nil?: false
    field :title, :string
    field :file, :string, allow_nil?: false
    field :audio, LumenViae.Rosary.Types.SignedAudio, allow_nil?: false

    field :lines, {:array, LumenViae.Rosary.Types.NarrationLine},
      description:
        "Each line of the recording's words and when it is heard, in seconds, for highlighting the line being read; null when this recording is not timed."
  end

  use AshGraphql.Type

  @impl true
  def graphql_type(_), do: :consecration_reading_clip
end
