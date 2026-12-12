defmodule LumenViae.Accounts.OauthAuthorizationCode do
  @moduledoc """
  The code an approval hands to a connecting client, which the client
  trades once, within ten minutes, for its tokens. Spent and expired codes
  are deleted by the OAuth server's expunger.

  Only the OAuth server touches this resource; nothing outside
  `lib/lumen_viae/accounts/` names it.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Accounts,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshAuthentication.Oauth2Server.AuthorizationCodeResource]

  postgres do
    table "oauth_authorization_codes"
    repo LumenViae.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      description "Records the code an approval handed out."

      accept [
        :client_id,
        :user_id,
        :redirect_uri,
        :code_challenge,
        :scope,
        :resource_uri,
        :expires_at
      ]
    end

    update :consume do
      description "Spends the code. A code already spent is refused."
      accept []
      validate absent(:consumed_at)
      change atomic_update(:consumed_at, expr(now()))
    end
  end

  policies do
    bypass AshAuthentication.Checks.AshAuthenticationInteraction do
      authorize_if always()
    end
  end

  attributes do
    uuid_v7_primary_key :id

    attribute :client_id, :uuid_v7, allow_nil?: false
    attribute :user_id, :uuid, allow_nil?: false
    attribute :redirect_uri, :string, allow_nil?: false
    attribute :code_challenge, :string, allow_nil?: false
    attribute :scope, :string, allow_nil?: false
    attribute :resource_uri, :string, allow_nil?: false
    attribute :expires_at, :utc_datetime_usec, allow_nil?: false
    attribute :consumed_at, :utc_datetime_usec

    create_timestamp :inserted_at
  end
end
