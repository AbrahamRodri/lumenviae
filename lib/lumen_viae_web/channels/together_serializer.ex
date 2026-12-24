defmodule LumenViaeWeb.TogetherSerializer do
  @moduledoc """
  Phoenix's own v2 JSON messages, for `LumenViaeWeb.TogetherSocket`, except
  that a message Phoenix could not read, or one for a topic that is no
  Rosary's, is taken as a heartbeat. Phoenix logs both, the message's own
  words included, and a host's join carries its key.
  """
  @behaviour Phoenix.Socket.Serializer

  alias Phoenix.Socket.Message
  alias Phoenix.Socket.V2.JSONSerializer

  @impl true
  defdelegate fastlane!(message), to: JSONSerializer

  @impl true
  defdelegate encode!(message), to: JSONSerializer

  @impl true
  def decode!(raw, opts) do
    with :text <- opts[:opcode],
         {:ok, [join_ref, ref, topic, event, payload]} <- Jason.decode(raw),
         true <- word?(join_ref) and word?(ref) and is_binary(event) and is_map(payload),
         true <- topic?(topic) do
      %Message{join_ref: join_ref, ref: ref, topic: topic, event: event, payload: payload}
    else
      _unreadable -> %Message{topic: "phoenix", event: "heartbeat", payload: %{}}
    end
  end

  defp word?(ref), do: is_nil(ref) or is_binary(ref) or is_integer(ref)

  defp topic?("phoenix"), do: true
  defp topic?(topic), do: is_binary(topic) and topic =~ ~r/\Atogether:[a-z2-7]{16}\z/
end
