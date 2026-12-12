defmodule LumenViae.Accounts.OauthServer do
  @moduledoc """
  The OAuth 2.1 server that lets an admin connect Claude to `/mcp`:
  AshAuthentication's, configured. See docs/MCP.md.

  A client registers itself, sends the admin to `/oauth/authorize`, and
  the admin signs in with the console's own email and password and
  approves it. From then on the client acts as that admin, and as nobody
  else: the policies and the version history see the admin.

  The router names this module, as it names `LumenViae.Accounts.Admin`,
  because the OAuth routes are declared per server.
  """
  use AshAuthentication.Oauth2Server,
    otp_app: :lumen_viae,
    user_resource: LumenViae.Accounts.Admin,
    issuer_url: {LumenViae.Accounts.Secrets, []},
    resource_url: {LumenViae.Accounts.Secrets, []},
    signing_secret: {LumenViae.Accounts.Secrets, []},
    client_resource: LumenViae.Accounts.OauthClient,
    authorization_code_resource: LumenViae.Accounts.OauthAuthorizationCode,
    refresh_token_resource: LumenViae.Accounts.OauthRefreshToken,
    consent_resource: LumenViae.Accounts.OauthConsent,
    scopes: ["mcp"],
    dcr_enabled?: true,
    sign_in_path: "/admin/login"
end
