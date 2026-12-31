defmodule Signup.Event.ReadyToOpen do
  @moduledoc """
  An event may open only once people can be told what to pay and how: a
  price, and a Venmo handle when Venmo is one of the ways.
  """
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context) do
    price = Ash.Changeset.get_attribute(changeset, :price_cents)
    methods = Ash.Changeset.get_attribute(changeset, :payment_methods) || []
    handle = Ash.Changeset.get_attribute(changeset, :venmo_handle)

    cond do
      is_nil(price) ->
        {:error, field: :price_cents, message: "set a price before opening registration"}

      price > 0 and methods == [] ->
        {:error,
         field: :payment_methods, message: "offer cash or Venmo before opening registration"}

      price > 0 and :venmo in methods and blank?(handle) ->
        {:error,
         field: :venmo_handle, message: "set the Venmo handle before opening registration"}

      true ->
        :ok
    end
  end

  defp blank?(value), do: is_nil(value) or String.trim(value) == ""
end
