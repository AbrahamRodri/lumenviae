defmodule LumenViae.Rosary.Errors.AutomatedClient do
  @moduledoc """
  A crawler tried to record a completion, or to count a devotion. The REST API's 403
  `automated_client`, with the same message; never worth retrying.

  Raised by `LumenViae.Rosary.Completion.NotAutomated`. The class is
  `:forbidden` so that it is a refusal of the caller, not of a value the
  caller sent.
  """
  use Splode.Error, fields: [:what], class: :forbidden

  def message(error), do: text(error)

  @doc false
  def text(%{what: what}), do: "Automated clients cannot record #{what || "completions"}"
end

defimpl AshJsonApi.ToJsonApiError, for: LumenViae.Rosary.Errors.AutomatedClient do
  # The fixed text: once the error has passed through an action, Splode
  # prefixes its message with "Bread Crumbs" that name the server's modules.
  def to_json_api_error(error) do
    %AshJsonApi.Error{
      id: Ash.UUID.generate(),
      status_code: 403,
      code: "automated_client",
      title: "AutomatedClient",
      detail: LumenViae.Rosary.Errors.AutomatedClient.text(error),
      meta: %{}
    }
  end
end

defimpl AshGraphql.Error, for: LumenViae.Rosary.Errors.AutomatedClient do
  # GraphQL's guard refuses a crawler before the mutation runs, so this is
  # only reached if that guard is ever bypassed; it answers the same way.
  def to_error(error) do
    message = LumenViae.Rosary.Errors.AutomatedClient.text(error)

    %{
      message: message,
      short_message: message,
      code: "automated_client",
      vars: %{},
      fields: []
    }
  end
end
