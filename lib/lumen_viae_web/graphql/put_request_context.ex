defmodule LumenViaeWeb.Graphql.PutRequestContext do
  @moduledoc """
  Puts what the server knows about a GraphQL request, and the client must
  not be allowed to say, into the Ash context every action receives: the
  caller's address (`LumenViaeWeb.ClientIP`, so the header Caddy writes and the
  peer, never `X-Forwarded-For`), its user agent, and whether it says it is
  a test (`LumenViaeWeb.TestTraffic`).

  The completion mutation reads all three. They come from the connection, never
  from the query's arguments, so a client cannot claim another address to
  dodge the rate limit or plant one in the analytics.

  Runs before `AshGraphql.Plug`, which hands this context to every action.
  """
  @behaviour Plug

  alias LumenViaeWeb.BotDetection
  alias LumenViaeWeb.ClientIP
  alias LumenViaeWeb.TestTraffic

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    Ash.PlugHelpers.set_context(conn, %{
      client_ip: ClientIP.from_conn(conn),
      user_agent: BotDetection.user_agent(conn),
      test_traffic: TestTraffic.test?(conn)
    })
  end
end
