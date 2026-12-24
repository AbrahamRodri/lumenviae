defmodule LumenViae.Together do
  @moduledoc """
  A Rosary prayed together: one phone leads, and every other phone that
  opened its link follows.

  No sound passes through here. Every phone plays the same recordings
  itself, and this only passes on the host's choices (the mysteries, the
  form, the voice, the speed) and the host's place (which prayer, how far
  into it, playing or paused, and when that was true).

  Each Rosary is a process (`LumenViae.Together.Room`) and nothing else:
  nothing is written to the database or the logs, there are no names and no
  accounts, and it is gone when it ends. A deploy ends them all; the host's
  phone opens the same one again when it reconnects.

  ## The code and the key

  The host's phone makes a random key and keeps it. The code in the link is
  the start of the key's hash (`code/1`), so holding the key proves who
  leads without the server having to remember it, and only the phone that
  began a Rosary can open it again after a deploy. Eighty bits of code
  cannot be found by guessing.

  The rooms are on this machine alone, as the rate limit's counters are:
  production runs one. With more, a room would need to be found across them.

  The protocol, message by message, is in `docs/PRAY_TOGETHER.md`.
  """

  alias LumenViae.Limits
  alias LumenViae.Limits.Backend
  alias LumenViae.Together.{Room, Shape}

  @registry LumenViae.Together.Registry
  @supervisor LumenViae.Together.Supervisor

  # Rosaries at once, on the whole machine: a ceiling on memory, far above
  # what the app sees
  @most_rooms 2_000
  @opened_per_window 60
  @window_ms :timer.minutes(10)

  @doc "The registry of open Rosaries and the supervisor they run under."
  def child_spec(_opts) do
    children = [
      {Registry, keys: :unique, name: @registry},
      {DynamicSupervisor, name: @supervisor, strategy: :one_for_one, max_children: @most_rooms}
    ]

    %{
      id: __MODULE__,
      type: :supervisor,
      # A Rosary the registry has forgotten could never be found again
      start: {Supervisor, :start_link, [children, [strategy: :one_for_all]]}
    }
  end

  @doc "The code a key leads: sixteen characters of a-z and 2-7."
  def code(key) when is_binary(key) do
    :sha256
    |> :crypto.hash(key)
    |> Base.encode32(case: :lower, padding: false)
    |> binary_part(0, 16)
  end

  @doc """
  The calling process leads the Rosary `code`, which is opened if it is not
  open yet. `rosary` is the host's choices and `place` where the host
  stands, both checked by `Shape`.

  `ip` is the host's address, for the limit on opening Rosaries; it is not
  kept with the Rosary.
  """
  def lead(code, key, rosary, place, ip \\ nil) do
    with true <-
           (is_binary(key) and byte_size(key) in 32..128 and code(key) == code) ||
             {:error, :refused},
         {:ok, rosary} <- Shape.rosary(rosary),
         {:ok, place} <- Shape.place(place, now()),
         {:ok, room} <- find_or_open(code, ip) do
      call(room, {:lead, self(), rosary, place})
    end
  end

  @doc "The calling process follows the Rosary `code`."
  def follow(code) do
    case Registry.lookup(@registry, code) do
      [{room, _}] -> call(room, {:follow, self()})
      [] -> {:error, :ended}
    end
  end

  @doc "The host's choices changed: another voice, another speed."
  def choose(room, rosary) do
    with {:ok, rosary} <- Shape.rosary(rosary), do: call(room, {:choose, self(), rosary})
  end

  @doc "The host moved, paused, went on or finished."
  def move(room, place) do
    with {:ok, place} <- Shape.place(place, now()), do: call(room, {:move, self(), place})
  end

  @doc "The host ends the Rosary for everyone."
  def finish(room), do: call(room, {:finish, self()})

  @doc "The clock every phone measures against, in milliseconds."
  def now, do: System.system_time(:millisecond)

  defp find_or_open(code, ip) do
    case Registry.lookup(@registry, code) do
      [{room, _}] -> {:ok, room}
      [] -> open(code, ip)
    end
  end

  defp open(code, ip) do
    if over_limit?(ip) do
      {:error, :busy}
    else
      name = {:via, Registry, {@registry, code}}

      case DynamicSupervisor.start_child(@supervisor, {Room, name: name}) do
        {:ok, room} -> {:ok, room}
        {:error, {:already_started, room}} -> {:ok, room}
        {:error, _full} -> {:error, :busy}
      end
    end
  end

  defp over_limit?(nil), do: false

  defp over_limit?(ip) do
    match?(
      {:deny, _},
      Backend.hit("together:" <> Limits.address(ip), @window_ms, @opened_per_window)
    )
  end

  # The Rosary may end between being found and being asked
  defp call(room, message) do
    GenServer.call(room, message)
  catch
    :exit, _gone -> {:error, :ended}
  end
end
