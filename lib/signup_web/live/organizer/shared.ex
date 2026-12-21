defmodule SignupWeb.Organizer.Shared do
  @moduledoc "What the organizer pages share: finding the event, its numbers, error text."

  @stat_loads [
    :spots_taken,
    :spots_left,
    :paid_spots,
    :held_spots,
    :waitlist_spots,
    :collected_cents,
    :cash_spots,
    :venmo_spots,
    :checked_in_spots
  ]

  def stat_loads, do: @stat_loads

  def event!(slug, actor, load \\ []) do
    case Signup.get_event_by_slug(slug, actor: actor, load: load) do
      {:ok, event} -> event
      {:error, _} -> raise SignupWeb.NotFound, "no event #{slug}"
    end
  end

  def registration!(event, id, actor) do
    with {:ok, registration} <- Signup.get_registration(id, actor: actor, load: [:contact]),
         true <- registration.event_id == event.id do
      registration
    else
      _ -> raise SignupWeb.NotFound, "no registration"
    end
  end

  def status_name(:draft), do: "Draft"
  def status_name(:open), do: "Registration open"
  def status_name(:closed), do: "Registration closed"
  def status_name(:archived), do: "Archived"

  @doc "The first readable message in an Ash error, for a flash."
  def error_message(%{errors: [first | _]}), do: error_message(first)

  def error_message(%{message: message, vars: vars}) when is_binary(message) do
    SignupWeb.Components.translate_error({message, vars || []}) |> capitalize()
  end

  def error_message(error) when is_exception(error), do: Exception.message(error)
  def error_message(_), do: "Something went wrong."

  defp capitalize(text), do: String.capitalize(String.first(text)) <> String.slice(text, 1..-1//1)
end
