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
  time. So for the same readers a read that filters, sorts or makes rows
  distinct by the hash, or loads a calculation or an aggregate written over
  it, is an error, and the hash is deselected again just before the read in
  case a caller selected it after this ran.

  What this cannot see, because Ash runs them outside a read's hooks:
  `Ash.count/2`, `Ash.exists?/2` and the other aggregate functions called
  on a query that was filtered after it was built for its action, an
  aggregate over the hash passed to them directly (`Ash.max/3`), a
  calculation over the hash added after the query was built, and a filter
  that reaches an admin through another resource's relationship.
  Only code can write those, and no code here does: the APIs and the MCP
  tools take public fields only, and the data browser at `/admin/data`,
  the one place an admin's own filter and sort reach this resource as
  written, has no column for the hash (the `admin` block on the resource),
  so it offers neither.
  """
  use Ash.Resource.Preparation

  alias Ash.Error.Query.InvalidFilterReference
  alias Ash.Error.Query.NoSuchField
  alias Ash.Error.Query.UnsortableField

  @hash :hashed_password

  @impl true
  def prepare(query, _opts, _context) do
    case query.context do
      %{private: %{ash_authentication?: true}} ->
        query

      %{private: %{password_hash?: true}} ->
        query

      _anyone_else ->
        query
        |> without_hash()
        |> Ash.Query.before_action(&without_hash/1)
    end
  end

  # Run twice: when the query is built for its action, which is all a
  # count or an exists gets, and again just before the read, when the
  # select, the filter and the sorts are what the caller finally made them.
  defp without_hash(query) do
    query
    |> Ash.Query.deselect([@hash])
    |> refuse(names_hash?(query.filter), InvalidFilterReference.exception(field: @hash))
    |> refuse(
      Enum.any?(sort_fields(query), &names_hash?/1),
      UnsortableField.exception(resource: query.resource, field: @hash)
    )
    |> refuse(
      Enum.any?(loaded(query), &names_hash?/1),
      NoSuchField.exception(resource: query.resource, field: @hash)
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

  defp loaded(query), do: Map.values(query.calculations) ++ Map.values(query.aggregates)

  defp names_hash?(nil), do: false
  defp names_hash?(@hash), do: true
  defp names_hash?(field) when is_atom(field), do: false
  defp names_hash?(%Ash.Resource.Attribute{name: name}), do: name == @hash
  defp names_hash?(%Ash.Query.Calculation{opts: opts}), do: names_hash?(opts[:expr])

  defp names_hash?(%Ash.Query.Aggregate{field: field, query: query}) do
    names_hash?(field) or names_hash?(query && query.filter)
  end

  # A filter, or the expression of a calculation. Calculations in it are
  # opened up, so one written over the hash counts too.
  defp names_hash?(expression) do
    expression
    |> Ash.Filter.list_refs(false, false, true, true)
    |> Enum.any?(&(&1.relationship_path == [] and Ash.Query.Ref.name(&1) == @hash))
  end
end
