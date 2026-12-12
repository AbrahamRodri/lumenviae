defmodule LumenViae.Rosary.DevotionTally.DiscardTest do
  @moduledoc """
  Answers a test as if its devotion had been counted, and counts nothing.

  A test is a request with `:test_traffic` in the action context, which only
  the server sets (`LumenViaeWeb.TestTraffic`). The checks and the limit
  have run by then, so a refusal is the one a real client would get.
  """
  use Ash.Resource.Change

  @impl true
  def change(%{context: %{test_traffic: true}} = changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      uncounted = struct(changeset.resource, Map.merge(changeset.attributes, %{id: 0, count: 0}))
      Ash.Changeset.set_result(changeset, {:ok, uncounted})
    end)
  end

  def change(changeset, _opts, _context), do: changeset
end
