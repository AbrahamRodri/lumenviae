defmodule Signup.Registration.Changes.PayOnTheSpot do
  @moduledoc """
  A walk-up who paid at the table is `paid` the moment they are added; one
  who will pay later is `held` like anyone else.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, context) do
    case Ash.Changeset.get_argument(changeset, :payment_method) do
      nil ->
        changeset

      method ->
        changeset
        |> Ash.Changeset.before_action(fn changeset ->
          if Ash.Changeset.get_attribute(changeset, :status) == :held do
            changeset
            |> Ash.Changeset.force_change_attribute(:status, :paid)
            |> Ash.Changeset.force_change_attribute(:payment_method, method)
            |> Signup.Registration.Changes.StampPayment.stamp(context)
          else
            changeset
          end
        end)
    end
  end
end
