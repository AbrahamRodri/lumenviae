defmodule LumenViae.Rosary.PageViewTally.Buffer do
  @moduledoc """
  Counts page views in memory and adds them to the day's tallies every few
  seconds, so that serving a page never waits for the database and a busy
  minute is a few writes rather than one per view.

  It holds counts under the same key the table does, and nothing about a
  request. A write that fails is put back and tried again at the next
  flush. A normal stop, a deploy included, writes what is held; a crash
  loses at most one interval of views, which is the trade.

  ## A ceiling on new rows

  The referrer and the campaign tags come from the request, so a script
  could make up a new one every time and grow the table by a row a view.
  After `@most_origins_a_day` different keys in a day, a view with one not
  yet seen that day is still counted against its page, with its referrer
  recorded as `(other)` and no tags. The paths are the router's own
  templates, so what is left is bounded.
  """
  use GenServer

  require Logger

  alias LumenViae.Rosary.PageViewTally

  @interval :timer.seconds(10)
  @most_origins_a_day 5_000
  @key [:day, :path, :referrer_host, :utm_source, :utm_medium, :utm_campaign]
  @other %{referrer_host: "(other)", utm_source: "", utm_medium: "", utm_campaign: ""}

  # Longer than the default five seconds, so that the last write has time
  # to finish when the machine is told to stop.
  def child_spec(opts) do
    %{id: __MODULE__, start: {__MODULE__, :start_link, [opts]}, shutdown: 10_000}
  end

  @doc """
  Starts the buffer. `:interval` is the time between flushes in
  milliseconds, or `nil` never to flush by itself (the test suite, whose
  database connections belong to each test); it defaults to the
  application's `:page_view_flush_interval`.
  """
  def start_link(opts) do
    {name, opts} = Keyword.pop(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc "Counts one view. Returns at once, whether or not the buffer is up."
  def count(view, server \\ __MODULE__) do
    GenServer.cast(server, {:count, Map.take(view, @key)})
  end

  @doc """
  Writes what is held now, in the calling process. Returns how many views
  were written, or `{:error, reason}` having put them back.
  """
  def flush(server \\ __MODULE__) do
    counts = GenServer.call(server, :take)

    with {:error, reason} <- write(counts) do
      GenServer.cast(server, {:put_back, counts})
      {:error, reason}
    end
  end

  @impl true
  def init(opts) do
    # So that terminate/2 runs when the supervisor stops it.
    Process.flag(:trap_exit, true)
    default = Application.get_env(:lumen_viae, :page_view_flush_interval, @interval)

    state = %{
      counts: %{},
      day: nil,
      origins: MapSet.new(),
      interval: Keyword.get(opts, :interval, default),
      most: Keyword.get(opts, :most_origins_a_day, @most_origins_a_day)
    }

    schedule(state)
    {:ok, state}
  end

  @impl true
  def handle_cast({:count, view}, state) do
    state = new_day(state, view.day)
    {view, state} = within_ceiling(view, state)
    {:noreply, %{state | counts: Map.update(state.counts, view, 1, &(&1 + 1))}}
  end

  def handle_cast({:put_back, counts}, state), do: {:noreply, put_back(state, counts)}

  @impl true
  def handle_call(:take, _from, state), do: {:reply, state.counts, %{state | counts: %{}}}

  @impl true
  def handle_info(:flush, state) do
    schedule(state)
    {:noreply, write_held(state)}
  end

  # Anything else, an exit signal from a linked process included.
  def handle_info(_other, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, %{interval: nil}), do: :ok
  def terminate(_reason, state), do: write_held(state)

  defp schedule(%{interval: nil}), do: :ok
  defp schedule(%{interval: interval}), do: Process.send_after(self(), :flush, interval)

  defp new_day(%{day: day} = state, day), do: state
  defp new_day(state, day), do: %{state | day: day, origins: MapSet.new()}

  defp within_ceiling(view, state) do
    cond do
      MapSet.member?(state.origins, view) -> {view, state}
      MapSet.size(state.origins) >= state.most -> {Map.merge(view, @other), state}
      true -> {view, %{state | origins: MapSet.put(state.origins, view)}}
    end
  end

  defp write_held(state) do
    case write(state.counts) do
      {:error, reason} ->
        # The reason alone: the counts hold nothing private, but a log line
        # per held page helps nobody.
        Logger.warning("Page views not written, kept for the next try: #{inspect(reason)}")
        state

      _written ->
        %{state | counts: %{}}
    end
  end

  defp put_back(state, counts),
    do: %{state | counts: Map.merge(state.counts, counts, fn _key, a, b -> a + b end)}

  defp write(counts) when counts == %{}, do: 0

  # All of it or none of it, so that a retry never counts a view twice.
  #
  # `authorize?: false`: a system write with nobody behind it, of counts this
  # module made, on an action no API exposes (docs/ARCHITECTURE.md).
  defp write(counts) do
    rows = Enum.map(counts, fn {view, count} -> Map.put(view, :count, count) end)

    result =
      Ash.bulk_create(rows, PageViewTally, :add_views,
        authorize?: false,
        transaction: :all,
        return_errors?: true,
        stop_on_error?: true
      )

    case result do
      %Ash.BulkResult{status: :success} -> counts |> Map.values() |> Enum.sum()
      %Ash.BulkResult{errors: errors} -> {:error, errors}
    end
  rescue
    exception -> {:error, exception}
  catch
    :exit, reason -> {:error, reason}
  end
end
