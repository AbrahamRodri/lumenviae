defmodule LumenViae.Rosary.BookEntry.LastPlace do
  @moduledoc "A new entry given no `position` goes after every other."
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      case Ash.Changeset.get_attribute(changeset, :position) do
        nil ->
          last = Ash.max!(changeset.resource, :position, Ash.Context.to_opts(context))
          Ash.Changeset.force_change_attribute(changeset, :position, (last || 0) + 1)

        _given ->
          changeset
      end
    end)
  end
end
