defmodule LumenViae.Rosary.DevotionTally.EventIsKnown do
  @moduledoc """
  Refuses an event that is not in `LumenViae.Rosary.DevotionEvents`, with
  an error that answers 422 over `/api/v2`
  (`LumenViae.Rosary.Errors.UnknownEvent`).
  """
  use Ash.Resource.Validation

  alias LumenViae.Rosary.DevotionEvents
  alias LumenViae.Rosary.Errors.UnknownEvent

  @impl true
  def validate(changeset, _opts, _context) do
    event = Ash.Changeset.get_argument(changeset, :event)

    # A missing event is the argument's own error.
    if is_nil(event) or event in DevotionEvents.slugs(),
      do: :ok,
      else: {:error, UnknownEvent.exception([])}
  end
end
