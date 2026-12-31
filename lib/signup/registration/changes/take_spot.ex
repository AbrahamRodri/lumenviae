defmodule Signup.Registration.Changes.TakeSpot do
  @moduledoc """
  Hands out spots under the cap, inside the action's transaction, with the
  event's row locked (`SELECT ... FOR UPDATE`) while the taken spots are
  counted. A second registration for the same event waits on the lock
  until the first commits, then counts it. Two people can never both get
  spot 60.

  Under the cap the registration is `held` and owes the price times the
  quantity. With no spot left it is `waitlisted` and owes nothing, when the
  event keeps a waitlist and the caller allows it (the public form);
  otherwise, and when someone asks for more tickets than are left, it is an
  error that says how many are left.

  Used by `:register`, `:walk_up` (`waitlist?: false`) and `:promote`
  (`waitlist?: false`).
  """
  use Ash.Resource.Change

  require Ash.Query

  @answer_max 500

  @impl true
  def change(changeset, opts, _context) do
    waitlist? = Keyword.get(opts, :waitlist?, true)

    Ash.Changeset.before_action(changeset, fn changeset ->
      event_id = Ash.Changeset.get_attribute(changeset, :event_id)
      quantity = Ash.Changeset.get_attribute(changeset, :quantity) || 1

      case lock_event(event_id) do
        nil ->
          Ash.Changeset.add_error(changeset, field: :event_id, message: "event not found")

        event ->
          changeset
          |> check_open(event)
          |> check_quantity(event, quantity)
          |> check_answers(event)
          |> check_not_registered(event)
          |> assign_status(event, quantity, waitlist?)
      end
    end)
  end

  # The lock is taken on a plain read of the row; the aggregate is counted
  # afterwards in its own statement, which then sees every registration
  # committed before the lock was granted.
  defp lock_event(nil), do: nil

  defp lock_event(event_id) do
    Signup.Event
    |> Ash.Query.filter(id == ^event_id)
    |> Ash.Query.lock(:for_update)
    |> Ash.read_one!(authorize?: false)
    |> case do
      nil -> nil
      event -> Ash.load!(event, [:spots_taken], authorize?: false)
    end
  end

  # An organizer may add a walk-up or move someone up while the public form
  # is closed; the public may only register while it is open.
  defp check_open(changeset, event) do
    if changeset.action.name == :register and event.status != :open do
      Ash.Changeset.add_error(changeset,
        field: :event_id,
        message: "registration is not open"
      )
    else
      changeset
    end
  end

  defp check_quantity(changeset, event, quantity) do
    if quantity > event.max_per_order do
      Ash.Changeset.add_error(changeset,
        field: :quantity,
        message: "at most #{event.max_per_order} tickets at a time"
      )
    else
      changeset
    end
  end

  defp check_answers(%{action: %{name: :promote}} = changeset, _event), do: changeset

  defp check_answers(changeset, event) do
    answers = Ash.Changeset.get_attribute(changeset, :answers) || %{}

    missing =
      for %{"key" => key, "required" => true} = question <- event.questions,
          blank?(Map.get(answers, key)),
          do: question["label"] || key

    case missing do
      [] ->
        Ash.Changeset.force_change_attribute(changeset, :answers, known_answers(answers, event))

      labels ->
        Ash.Changeset.add_error(changeset,
          field: :answers,
          message: "please answer: #{Enum.join(labels, ", ")}"
        )
    end
  end

  # Only the event's own questions are kept, as trimmed text of at most
  # @answer_max characters; blanks and anything that is not text are dropped.
  defp known_answers(answers, event) do
    keys = Enum.map(event.questions, & &1["key"])

    for {key, value} when is_binary(value) <- answers,
        key in keys,
        value = value |> String.trim() |> String.slice(0, @answer_max),
        not blank?(value),
        into: %{},
        do: {key, value}
  end

  defp check_not_registered(%{action: %{name: :promote}} = changeset, _event), do: changeset

  defp check_not_registered(changeset, event) do
    contact_id = Ash.Changeset.get_attribute(changeset, :contact_id)

    already? =
      contact_id &&
        Signup.Registration
        |> Ash.Query.filter(event_id == ^event.id and contact_id == ^contact_id)
        |> Ash.exists?(authorize?: false)

    if already? do
      Ash.Changeset.add_error(changeset,
        field: :email,
        message: "this email is already registered for this event"
      )
    else
      changeset
    end
  end

  defp assign_status(%{valid?: false} = changeset, _event, _quantity, _waitlist?), do: changeset

  defp assign_status(changeset, event, quantity, waitlist?) do
    left = event.capacity - event.spots_taken

    cond do
      quantity <= left ->
        changeset
        |> Ash.Changeset.force_change_attribute(:status, :held)
        |> Ash.Changeset.force_change_attribute(
          :amount_cents,
          (event.price_cents || 0) * quantity
        )

      left > 0 ->
        Ash.Changeset.add_error(changeset,
          field: :quantity,
          message: "only #{left} left"
        )

      waitlist? and event.waitlist_enabled ->
        changeset
        |> Ash.Changeset.force_change_attribute(:status, :waitlisted)
        |> Ash.Changeset.force_change_attribute(:amount_cents, 0)

      true ->
        Ash.Changeset.add_error(changeset, field: :quantity, message: "the event is full")
    end
  end

  defp blank?(nil), do: true
  defp blank?(value) when is_binary(value), do: String.trim(value) == ""
  defp blank?(_value), do: true
end
