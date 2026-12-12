defmodule LumenViae.Accounts.Secrets do
  @moduledoc """
  Hands AshAuthentication the secret that signs admin session tokens.

  Read from `config :lumen_viae, :token_signing_secret` at call time:
  dev.exs and test.exs fix one, and in production runtime.exs takes
  `TOKEN_SIGNING_SECRET` or derives one from `SECRET_KEY_BASE`.

  Also hands the OAuth server (`LumenViae.Accounts.OauthServer`) its three:
  the address it answers at, the address of the MCP server it guards, and
  the secret that signs its access tokens. That secret is derived from the
  one above and never equal to it, so an MCP token is not a console
  session, nor the reverse.
  """
  use AshAuthentication.Secret

  def secret_for(
        [:authentication, :tokens, :signing_secret],
        LumenViae.Accounts.Admin,
        _opts,
        _context
      ) do
    Application.fetch_env(:lumen_viae, :token_signing_secret)
  end

  def secret_for([:signing_secret], LumenViae.Accounts.OauthServer, _opts, _context) do
    with {:ok, secret} <- Application.fetch_env(:lumen_viae, :token_signing_secret) do
      {:ok, Base.encode64(:crypto.mac(:hmac, :sha256, secret, "lumen_viae mcp oauth signing"))}
    end
  end

  def secret_for([:issuer_url], LumenViae.Accounts.OauthServer, _opts, _context),
    do: {:ok, LumenViaeWeb.Endpoint.url()}

  def secret_for([:resource_url], LumenViae.Accounts.OauthServer, _opts, _context),
    do: {:ok, LumenViaeWeb.Endpoint.url() <> "/mcp"}
end
