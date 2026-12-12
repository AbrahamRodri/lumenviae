defmodule LumenViae.Rosary.Errors.UnknownEvent do
  @moduledoc """
  A client reported a devotion this server does not count. A 422 over
  `/api/v2`, so an app can tell it from a malformed request: a newer app
  talking to an older server gets it, and drops the event.

  The event sent is not repeated in the answer or the log.
  """
  use Splode.Error, fields: [], class: :invalid

  @message "is not a devotion this server counts"

  def message(_error), do: @message

  @doc false
  def text, do: @message
end

defimpl AshJsonApi.ToJsonApiError, for: LumenViae.Rosary.Errors.UnknownEvent do
  def to_json_api_error(_error) do
    %AshJsonApi.Error{
      id: Ash.UUID.generate(),
      status_code: 422,
      code: "unknown_event",
      title: "UnknownEvent",
      detail: LumenViae.Rosary.Errors.UnknownEvent.text(),
      source_pointer: "/data/attributes/event",
      meta: %{}
    }
  end
end
