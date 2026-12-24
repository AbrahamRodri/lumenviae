defmodule LumenViae.Together.Room do
  @moduledoc """
  One Rosary being prayed together (`LumenViae.Together`): the host's
  choices and place, and the processes of the phones connected to it.

  It tells each phone's process what changed as `{:together, event,
  payload}`. The host dropping out does not end it: the phones go on by
  themselves and the host takes the lead again on return. It ends when the
  host ends it, when the host has been away for `:host_away_ms`, or after
  `:longest_ms`, whatever happens.
  """
  use GenServer, restart: :temporary

  @most_guests 20
  @host_away_ms :timer.minutes(30)
  @longest_ms :timer.hours(6)

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: opts[:name])

  @impl true
  def init(opts) do
    Process.send_after(self(), :longest, opts[:longest_ms] || @longest_ms)
    host_away_ms = opts[:host_away_ms] || @host_away_ms

    {:ok,
     %{
       host: nil,
       guests: %{},
       rosary: nil,
       place: nil,
       host_away_ms: host_away_ms,
       # Away until it leads: a phone lost while opening leaves no Rosary
       away: Process.send_after(self(), :host_away, host_away_ms)
     }}
  end

  @impl true
  def handle_call({:lead, pid, rosary, place}, _from, state) do
    state = state |> release_host() |> host_back()

    # A host reconnecting may not say where it stands yet
    state = %{
      state
      | host: {pid, Process.monitor(pid)},
        rosary: rosary,
        place: place || state.place
    }

    tell_guests(state, "rosary", state.rosary)
    if state.place, do: tell_guests(state, "place", state.place)
    tell_guests(state, "host", %{here: true})
    {:reply, {:ok, self(), view(state)}, state}
  end

  def handle_call({:follow, _pid}, _from, %{rosary: nil} = state) do
    {:reply, {:error, :ended}, state}
  end

  def handle_call({:follow, _pid}, _from, %{guests: guests} = state)
      when map_size(guests) >= @most_guests do
    {:reply, {:error, :full}, state}
  end

  def handle_call({:follow, pid}, _from, state) do
    state = put_in(state.guests[pid], Process.monitor(pid))
    tell_people(state)
    {:reply, {:ok, self(), view(state)}, state}
  end

  def handle_call({:choose, pid, rosary}, _from, %{host: {pid, _}} = state) do
    state = %{state | rosary: rosary}
    tell_guests(state, "rosary", rosary)
    {:reply, :ok, state}
  end

  def handle_call({:move, pid, place}, _from, %{host: {pid, _}} = state) do
    state = %{state | place: place}
    tell_guests(state, "place", place)
    {:reply, :ok, state}
  end

  def handle_call({:finish, pid}, _from, %{host: {pid, _}} = state) do
    tell_guests(state, "ended", %{})
    {:stop, :normal, :ok, state}
  end

  # A guest, or a host whose place another connection has taken
  def handle_call(_message, _from, state), do: {:reply, {:error, :refused}, state}

  @impl true
  def handle_info({:DOWN, ref, :process, _pid, _why}, %{host: {_, ref}} = state) do
    tell_guests(state, "host", %{here: false})
    away = Process.send_after(self(), :host_away, state.host_away_ms)
    {:noreply, %{state | host: nil, away: away}}
  end

  def handle_info({:DOWN, _ref, :process, pid, _why}, state) do
    {_, state} = pop_in(state.guests[pid])
    tell_people(state)
    {:noreply, state}
  end

  # A timer that fired just as the host came back is not acted on
  def handle_info(:host_away, %{host: nil} = state), do: stop(state)
  def handle_info(:host_away, state), do: {:noreply, state}
  def handle_info(:longest, state), do: stop(state)

  defp stop(state) do
    tell_guests(state, "ended", %{})
    with {pid, _} <- state.host, do: send(pid, {:together, "ended", %{}})
    {:stop, :normal, state}
  end

  # The same phone on an older connection: told nothing, since the Rosary
  # goes on, and refused if it still tries to lead
  defp release_host(%{host: {_pid, ref}} = state) do
    Process.demonitor(ref, [:flush])
    %{state | host: nil}
  end

  defp release_host(state), do: state

  defp host_back(%{away: nil} = state), do: state

  defp host_back(%{away: timer} = state) do
    Process.cancel_timer(timer)
    %{state | away: nil}
  end

  defp view(state) do
    %{
      rosary: state.rosary,
      place: state.place,
      people: map_size(state.guests),
      host: state.host != nil
    }
  end

  defp tell_people(state) do
    people = %{count: map_size(state.guests)}
    with {pid, _} <- state.host, do: send(pid, {:together, "people", people})
    :ok
  end

  defp tell_guests(state, event, payload) do
    for {pid, _ref} <- state.guests, do: send(pid, {:together, event, payload})
    :ok
  end
end
