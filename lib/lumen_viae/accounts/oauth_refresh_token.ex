defmodule LumenViae.Accounts.OauthRefreshToken do
  @moduledoc """
  What keeps a connection open once an admin has approved it. A client
  holds one refresh token (30 days), and each use replaces it with the
  next in the same chain; presenting an old one again revokes the whole
  chain. Only a hash is stored.

  Access tokens are signed, not stored, and last an hour. `/mcp` asks on
  every request whether the chain an access token came from is still live
  (`LumenViae.Accounts.connection_live?/1`), so revoking a chain, as a new
  password does (`Admin.DisconnectClients`), ends it at once.

  Only the OAuth server and `LumenViae.Accounts` touch this resource;
  nothing outside `lib/lumen_viae/accounts/` names it.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Accounts,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshAuthentication.Oauth2Server.RefreshTokenResource]

  postgres do
    table "oauth_refresh_tokens"
    repo LumenViae.Repo

    custom_indexes do
      index [:chain_id]
      index [:user_id]
    end
  end

  actions do
    defaults [:read, :destroy]

    create :issue do
      description "Stores a refresh token's hash as it is handed out."

      accept [
        :id,
        :chain_id,
        :generation,
        :token_hash,
        :client_id,
        :user_id,
        :scope,
        :resource_uri,
        :expires_at
      ]
    end

    update :rotate do
      description "Marks the token replaced by the next in its chain."
      accept []
      argument :rotated_to_id, :uuid_v7, allow_nil?: false
      change AshAuthentication.Oauth2Server.Changes.RotateRefreshToken
    end

    update :revoke do
      description "Ends the token. Revoking a chain revokes each of its rows."
      accept []
      change atomic_update(:revoked_at, expr(now()))
    end
  end

  policies do
    bypass AshAuthentication.Checks.AshAuthenticationInteraction do
      authorize_if always()
    end
  end

  attributes do
    attribute :id, :uuid_v7 do
      primary_key? true
      allow_nil? false
      public? true
      writable? true
      default &Ash.UUIDv7.generate/0
    end

    attribute :token_hash, :string, allow_nil?: false, sensitive?: true
    attribute :client_id, :uuid_v7, allow_nil?: false
    attribute :user_id, :uuid, allow_nil?: false
    attribute :scope, :string, allow_nil?: false
    attribute :resource_uri, :string, allow_nil?: false
    attribute :expires_at, :utc_datetime_usec, allow_nil?: false
    attribute :chain_id, :uuid_v7, allow_nil?: false
    attribute :generation, :integer, allow_nil?: false, default: 0
    attribute :rotated_to_id, :uuid_v7
    attribute :rotated_at, :utc_datetime_usec
    attribute :revoked_at, :utc_datetime_usec

    create_timestamp :inserted_at
  end

  identities do
    identity :by_token_hash, [:token_hash]
  end
end
