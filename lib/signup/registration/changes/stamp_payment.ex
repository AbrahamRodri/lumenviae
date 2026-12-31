defmodule Signup.Registration.Changes.StampPayment do
  @moduledoc "Records when a registration was marked paid, and by which organizer."
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, context), do: stamp(changeset, context)

  @doc false
  def stamp(changeset, context) do
    changeset
    |> Ash.Changeset.force_change_attribute(:paid_at, DateTime.utc_now())
    |> Ash.Changeset.force_change_attribute(:paid_by, organizer_name(context.actor))
  end

  defp organizer_name(nil), do: nil
  defp organizer_name(%{email: email}) when not is_nil(email), do: to_string(email)
  defp organizer_name(_actor), do: nil
end
