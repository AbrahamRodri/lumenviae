defmodule LumenViae.Accounts.Admin.DisconnectClients do
  @moduledoc """
  Ends every MCP connection an admin has approved, when their password is
  replaced: the refresh tokens are revoked, which `/mcp` checks on every
  request, and unspent codes and the approvals themselves are deleted.

  A new password already signs the admin out of every browser. Without
  this, a client approved by whoever knew the old one would go on acting
  as the admin.
  """
  use Ash.Resource.Change

  require Ash.Query

  alias LumenViae.Accounts.{OauthAuthorizationCode, OauthConsent, OauthRefreshToken}

  # These rows are the OAuth server's alone, and its policies know it by
  # this context.
  @as_oauth_server [context: %{private: %{ash_authentication?: true}}]

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, admin ->
      disconnect(admin.id)
      {:ok, admin}
    end)
  end

  defp disconnect(admin_id) do
    OauthRefreshToken
    |> Ash.Query.filter(user_id == ^admin_id and is_nil(revoked_at))
    |> Ash.bulk_update!(:revoke, %{}, @as_oauth_server)

    for resource <- [OauthAuthorizationCode, OauthConsent] do
      resource
      |> Ash.Query.filter(user_id == ^admin_id)
      |> Ash.bulk_destroy!(:destroy, %{}, @as_oauth_server)
    end
  end
end
