defmodule LumenViae.Accounts.OauthClient do
  @moduledoc """
  An application that may ask an admin to connect it to the MCP server at
  `/mcp`: claude.ai, the Claude apps and Claude Code. See docs/MCP.md.

  A client registers itself (`POST /oauth/register`, RFC 7591), because
  that is how Claude adds a connector, so anybody may create a row. A row
  is worth nothing on its own: access needs an admin to sign in and
  approve the client. `KnownRedirects` closes the one trick left, a
  stranger's client calling itself Claude and collecting the approval, by
  refusing any client that would send it anywhere but Claude or the
  admin's own machine.

  Only the OAuth server touches this resource; nothing outside
  `lib/lumen_viae/accounts/` names it.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Accounts,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "oauth_clients"
    repo LumenViae.Repo

    migration_defaults grant_types: "nil", response_types: "nil"
  end

  actions do
    defaults [:read, :destroy]

    create :register do
      description "Registers a client that asked to connect."

      accept [
        :client_name,
        :redirect_uris,
        :grant_types,
        :response_types,
        :token_endpoint_auth_method,
        :scope
      ]

      validate LumenViae.Accounts.OauthClient.KnownRedirects
    end
  end

  policies do
    bypass AshAuthentication.Checks.AshAuthenticationInteraction do
      authorize_if always()
    end
  end

  attributes do
    uuid_v7_primary_key :id

    attribute :client_name, :string do
      allow_nil? false
      constraints max_length: 255
    end

    attribute :redirect_uris, {:array, :string} do
      allow_nil? false
      constraints max_length: 10, items: [max_length: 2048]
    end

    attribute :grant_types, {:array, :string}, allow_nil?: false, default: ["authorization_code"]
    attribute :response_types, {:array, :string}, allow_nil?: false, default: ["code"]
    attribute :token_endpoint_auth_method, :string, allow_nil?: false, default: "none"
    attribute :scope, :string

    create_timestamp :inserted_at
    update_timestamp :updated_at
  end
end
