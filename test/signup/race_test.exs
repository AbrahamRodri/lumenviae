defmodule Signup.RaceTest do
  @moduledoc """
  The last spots, wanted by many callers at once. In the shared sandbox the
  callers share one connection, so this proves the counting under
  concurrent callers rather than the row lock itself; the lock is the
  `FOR UPDATE` in `Signup.Registration.Changes.TakeSpot`.
  """
  use LumenViae.DataCase, async: false

  import Signup.Test.Fixtures

  test "twenty people at once for the last three spots: three held, the rest waitlisted" do
    event = event_fixture(%{capacity: 3})

    results =
      1..20
      |> Task.async_stream(fn _ -> register(event) end, max_concurrency: 20, timeout: 30_000)
      |> Enum.map(fn {:ok, {:ok, registration}} -> registration.status end)

    assert Enum.count(results, &(&1 == :held)) == 3
    assert Enum.count(results, &(&1 == :waitlisted)) == 17

    event = Signup.get_event!(event.id, actor: organizer(), load: [:spots_taken])
    assert event.spots_taken == 3
  end
end
