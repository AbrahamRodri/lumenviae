defmodule Signup.Registration.Changes.AttachContact do
  @moduledoc """
  Finds or creates the contact for the person on the form, by email, and
  points the registration at it. A returning email updates the name and
  phone; a walk-up with no email gets a contact of their own.

  Ticking "email me about future events" records the opt-in with where it
  was given. Leaving it unticked never removes an earlier yes.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      attrs = %{
        email: Ash.Changeset.get_argument(changeset, :email),
        first_name: trim(Ash.Changeset.get_argument(changeset, :first_name)),
        last_name: trim(Ash.Changeset.get_argument(changeset, :last_name)),
        phone: trim(Ash.Changeset.get_argument(changeset, :phone)),
        source: Ash.Changeset.get_attribute(changeset, :source)
      }

      opts = Ash.Context.to_opts(context)

      with {:ok, contact} <- Ash.create(Signup.Contact, attrs, [action: :upsert] ++ opts),
           {:ok, contact} <- maybe_opt_in(contact, changeset, opts) do
        Ash.Changeset.force_change_attribute(changeset, :contact_id, contact.id)
      else
        {:error, error} -> Ash.Changeset.add_error(changeset, error)
      end
    end)
  end

  defp maybe_opt_in(contact, changeset, opts) do
    if Ash.Changeset.get_argument(changeset, :marketing_opt_in) do
      source = "registration: " <> to_string(Ash.Changeset.get_attribute(changeset, :source))
      Ash.update(contact, %{source: source}, [action: :opt_in] ++ opts)
    else
      {:ok, contact}
    end
  end

  defp trim(nil), do: nil

  defp trim(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end
end
