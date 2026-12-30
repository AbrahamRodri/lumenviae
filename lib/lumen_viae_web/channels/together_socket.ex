defmodule LumenViaeWeb.TogetherSocket do
  @moduledoc """
  The app's live connection for a Rosary prayed together
  (`LumenViae.Together`), at `/together/websocket`. No account and no
  token: a Rosary is reached by its code and led by its key, both checked
  as its channel is joined.

  Nothing here is logged: a join's parameters would put the key in the
  journal. `TogetherSerializer` keeps a malformed message from doing it.
  """
  use Phoenix.Socket, log: false

  channel "together:*", LumenViaeWeb.TogetherChannel

  @impl true
  def connect(_params, socket, connect_info) do
    {:ok, assign(socket, :ip, LumenViaeWeb.ClientIP.from_connect_info(connect_info))}
  end

  # Nobody is named, so there is nobody to name a connection after
  @impl true
  def id(_socket), do: nil
end
