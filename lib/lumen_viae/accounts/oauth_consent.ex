defmodule LumenViae.Accounts.OauthConsent do
  @moduledoc """
  An admin's approval of one client, so connecting the same client again
  does not ask twice. A new password deletes the admin's approvals with
  their connections (`Admin.DisconnectClients`).

  Only the OAuth server and `LumenViae.Accounts` touch this resource;
  nothing outside `lib/lumen_viae/accounts/` names it.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Accounts,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "oauth_consents"
    repo LumenViae.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :grant do
      description "Records that an admin approved a client."
      accept [:user_id, :client_id, :scope]
      upsert? true
      upsert_identity :by_user_client
      upsert_fields [:scope, :granted_at]
      change set_attribute(:granted_at, &DateTime.utc_now/0)
    end
  end

  policies do
    bypass AshAuthentication.Checks.AshAuthenticationInteraction do
      authorize_if always()
    end
  end

  attributes do
    uuid_v7_primary_key :id

    attribute :user_id, :uuid, allow_nil?: false
    attribute :client_id, :uuid_v7, allow_nil?: false
    attribute :scope, :string, allow_nil?: false
    attribute :granted_at, :utc_datetime_usec, allow_nil?: false
  end

  identities do
    identity :by_user_client, [:user_id, :client_id]
  end
end
