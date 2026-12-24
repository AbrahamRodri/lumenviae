defmodule LumenViaeWeb.TogetherChannel do
  @moduledoc """
  One phone's part in a Rosary prayed together, on the topic
  `together:<code>`. The messages are in `docs/PRAY_TOGETHER.md`; what they
  may carry is checked by the domain (`LumenViae.Together`).

  A channel's own process is what the Rosary knows a phone by, so a phone
  that goes is counted out when its process ends.
  """
  use Phoenix.Channel, log_join: false, log_handle_in: false

  alias LumenViae.Together

  # A host sends its place at each prayer and each press; a phone measures
  # the clock a few times a minute. Past this a message is dropped.
  @window_ms 5_000
  @most_messages 40

  @impl true
  def join("together:" <> code, %{"key" => key} = params, socket) do
    code
    |> Together.lead(key, params["rosary"], params["place"], socket.assigns.ip)
    |> joined(socket)
  end

  def join("together:" <> code, _params, socket), do: code |> Together.follow() |> joined(socket)

  defp joined({:ok, room, view}, socket) do
    # The Rosary's process going (a crash) must not leave a phone waiting
    Process.monitor(room)
    {:ok, Map.put(view, :now, Together.now()), assign(socket, room: room, spent: {0, 0})}
  end

  defp joined({:error, reason}, _socket), do: {:error, %{reason: reason}}

  @impl true
  def handle_in(event, payload, socket) do
    case spend(socket) do
      {:ok, socket} -> answer(event, payload, socket)
      {:over, socket} -> {:reply, {:error, %{reason: :too_many}}, socket}
    end
  end

  defp answer("clock", _payload, socket), do: {:reply, {:ok, %{now: Together.now()}}, socket}

  defp answer("place", place, socket),
    do: answered(Together.move(socket.assigns.room, place), socket)

  defp answer("rosary", rosary, socket),
    do: answered(Together.choose(socket.assigns.room, rosary), socket)

  defp answer("end", _payload, socket), do: answered(Together.finish(socket.assigns.room), socket)
  defp answer(_unknown, _payload, socket), do: answered({:error, :invalid}, socket)

  defp answered(:ok, socket), do: {:reply, :ok, socket}
  defp answered({:error, reason}, socket), do: {:reply, {:error, %{reason: reason}}, socket}

  @impl true
  def handle_info({:together, event, payload}, socket) do
    push(socket, event, payload)
    {:noreply, socket}
  end

  def handle_info({:DOWN, _ref, :process, room, why}, %{assigns: %{room: room}} = socket) do
    # Ended in the ordinary way, the Rosary has said so itself
    if why not in [:normal, :noproc], do: push(socket, "lost", %{})
    {:stop, :normal, socket}
  end

  defp spend(socket) do
    window = div(System.monotonic_time(:millisecond), @window_ms)

    spent =
      case socket.assigns.spent do
        {^window, count} -> count + 1
        _older -> 1
      end

    socket = assign(socket, :spent, {window, spent})
    if spent > @most_messages, do: {:over, socket}, else: {:ok, socket}
  end
end
