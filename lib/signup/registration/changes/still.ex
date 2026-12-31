defmodule Signup.Registration.Changes.Still do
  @moduledoc """
  Rereads the registration with its row locked, inside the action's
  transaction, and stops the action unless it is still in one of the
  given statuses (and, with `checked_in: false`, still not checked in).

  The action's own validations judge the copy the organizer's page
  loaded, which another organizer may have changed since: without this,
  a page left open on a held spot could mark paid a spot someone else
  had cancelled and given away, putting the event past its cap.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      case Ash.get(Signup.Registration, changeset.data.id, lock: :for_update, authorize?: false) do
        {:ok, fresh} -> check(%{changeset | data: fresh}, fresh, opts)
        {:error, error} -> Ash.Changeset.add_error(changeset, error)
      end
    end)
  end

  defp check(changeset, fresh, opts) do
    cond do
      fresh.status not in Keyword.fetch!(opts, :status) ->
        Ash.Changeset.add_error(changeset,
          field: :status,
          message: Keyword.fetch!(opts, :message)
        )

      Keyword.get(opts, :checked_in) == false and not is_nil(fresh.checked_in_at) ->
        Ash.Changeset.add_error(changeset,
          field: :checked_in_at,
          message: Keyword.fetch!(opts, :checked_in_message)
        )

      true ->
        changeset
    end
  end
end
