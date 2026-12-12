defmodule LumenViae.Accounts.OauthClient.KnownRedirects do
  @moduledoc """
  Holds a registering client to the places an approval may be sent: the
  hosts in `config :lumen_viae, :oauth_redirect_hosts` over https, and the
  admin's own machine (Claude Code listens on a local port).

  Registration is open, and the name on the approval page is whatever the
  client said. Without this, anybody could register "Claude" with an
  address of their own, send an admin the link, and be handed the console
  by one click on Approve.

  Registering is not the only place it matters. For a local address the
  OAuth server lets the port differ between registering and asking for
  approval, and compares the two addresses' parts, not the whole text: an
  address that Elixir reads as `localhost` and a browser as another host
  would pass. So `LumenViaeWeb.Plugs.KnownRedirect` asks `known?/1` again of
  the address each approval is asked for.
  """
  use Ash.Resource.Validation

  @loopback ["localhost", "127.0.0.1", "::1"]

  @impl true
  def validate(changeset, _opts, _context) do
    uris = Ash.Changeset.get_attribute(changeset, :redirect_uris) || []

    if Enum.all?(uris, &known?/1),
      do: :ok,
      else: {:error, field: :redirect_uris, message: "must be one of Claude's own addresses"}
  end

  @doc "Whether an approval may be sent to this address."
  def known?(uri) when is_binary(uri) do
    case URI.new(uri) do
      # Anything before an @ is there to make one host look like another.
      {:ok, %URI{userinfo: userinfo}} when is_binary(userinfo) -> false
      {:ok, %URI{scheme: "https", host: host, port: 443}} -> host in hosts()
      {:ok, %URI{scheme: "http", host: host}} -> host in @loopback
      _other -> false
    end
  end

  def known?(_not_an_address), do: false

  defp hosts, do: Application.fetch_env!(:lumen_viae, :oauth_redirect_hosts)
end
