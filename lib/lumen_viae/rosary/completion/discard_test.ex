defmodule LumenViae.Rosary.Completion.DiscardTest do
  @moduledoc """
  Takes a test's completion out again before it commits.

  A request that says it is a test (`:test_traffic` in the action context,
  which only the server sets; `LumenViaeWeb.TestTraffic`) is checked,
  limited, written and answered like any other, so whoever is testing sees
  what a real client sees. The row is then deleted in the same transaction,
  so no figure ever includes it. `Completion.Stamp` queues no place lookup
  for one.
  """
  use Ash.Resource.Change

  @impl true
  def change(%{context: %{test_traffic: true}} = changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, completion ->
      # `authorize?: false`: the public may not delete a completion, and this
      # one is the caller's own, not yet committed (docs/ARCHITECTURE.md).
      with :ok <- Ash.destroy(completion, authorize?: false), do: {:ok, completion}
    end)
  end

  def change(changeset, _opts, _context), do: changeset
end
