defmodule LumenViae.Accounts.Admin.HidePasswordHash do
  @moduledoc """
  Leaves `hashed_password` out of every read of admins that is not
  AshAuthentication's own.

  Signing in needs the hash, and AshAuthentication marks its reads with
  `private.ash_authentication?`. The one other reader is
  `LumenViae.Accounts.Admin.ConfirmActorPassword`, which checks the acting
  admin's own password before an account change and asks for the hash with
  `private.password_hash?`. Private context is set only by code: no API
  can send it. Nothing else gets the hash: an admin browsing
  admins in AshAdmin's data browser would otherwise be sent the hash
  behind a "show" toggle. A field policy cannot do this, because Ash
  applies field policies to public attributes only, and the hash is not
  public.

  Leaving it out of the rows is not enough. A filter or a sort on the hash
  runs in the database against the real value, so which admins match
  "contains ..." and which comes first would give it away a piece at a
  time; the data browser offers both on every column. So the same readers
  may not filter, sort or make rows distinct by the hash either: such a
  read is an error.
  """
  use Ash.Resource.Preparation

  alias Ash.Error.Query.InvalidFilterReference
  alias Ash.Error.Query.UnsortableField

  @hash :hashed_password

  @impl true
  def prepare(query, _opts, _context) do
    case query.context do
      %{private: %{ash_authentication?: true}} -> query
      %{private: %{password_hash?: true}} -> query
      _anyone_else ->
        query
        |> Ash.Query.deselect([@hash])
        |> Ash.Query.before_action(&refuse_hash_in_filter_and_sort/1)
    end
  end

  # Run just before the read, when the filter and the sorts are whatever
  # the caller and the action finally made them.
  defp refuse_hash_in_filter_and_sort(query) do
    query
    |> refuse(names_hash?(query.filter), InvalidFilterReference.exception(field: @hash))
    |> refuse(
      Enum.any?(sort_fields(query), &names_hash?/1),
      UnsortableField.exception(resource: query.resource, field: @hash)
    )
  end

  defp refuse(query, true, error), do: Ash.Query.add_error(query, error)
  defp refuse(query, false, _error), do: query

  defp sort_fields(query) do
    for sorts <- [query.sort, query.distinct, query.distinct_sort],
        sort <- List.wrap(sorts) do
      case sort do
        {field, _order} -> field
        field -> field
      end
    end
  end

  defp names_hash?(nil), do: false
  defp names_hash?(@hash), do: true
  defp names_hash?(field) when is_atom(field), do: false
  defp names_hash?(%{name: @hash}), do: true
  defp names_hash?(%Ash.Query.Calculation{opts: opts}), do: names_hash?(opts[:expr])

  # A filter, or the expression of a calculation sorted by. Calculations
  # in it are opened up, so one written over the hash counts too.
  defp names_hash?(expression) do
    expression
    |> Ash.Filter.list_refs(false, false, true, true)
    |> Enum.any?(&(&1.relationship_path == [] and Ash.Query.Ref.name(&1) == @hash))
  end
end
