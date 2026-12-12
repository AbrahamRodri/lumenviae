defmodule LumenViae.Accounts do
  @moduledoc """
  The console's admin accounts: who may sign in to `/admin`, and the
  session tokens that prove it.

  The domain's only public entry point, as `LumenViae.Rosary` is for the
  Rosary. Its resources are `LumenViae.Accounts.Admin` and
  `LumenViae.Accounts.Token`; sign-in itself is AshAuthentication's, through
  the routes `LumenViaeWeb.Router` declares for the admin resource. The
  `Oauth*` resources are how an admin connects Claude to the MCP server
  (`LumenViae.Accounts.OauthServer`, docs/MCP.md).

  There is no sign-up. Admins are made, and their passwords replaced, from
  the console's Admins screen (`add_admin/3`, `reset_admin_password/3`,
  `change_own_password/5`), each asking for the acting admin's own password,
  or from a production shell (`LumenViae.Release.create_admin/1`,
  `LumenViae.Release.reset_admin_password/1`), which runs `create_admin/3`
  and `set_admin_password/3` with `authorize?: false` because whoever holds
  that shell already holds the database. See docs/PROD_ACCESS.md.
  """
  use Ash.Domain,
    otp_app: :lumen_viae,
    extensions: [AshAdmin.Domain]

  # Browsable at /admin/data with the rest. Tokens are hidden there by
  # their policies: only AshAuthentication may read them.
  admin do
    show?(true)
  end

  resources do
    resource LumenViae.Accounts.Admin do
      define :create_admin, action: :create, args: [:email, :password]
      define :set_admin_password, action: :set_password, args: [:password]
      define :get_admin_by_email, action: :get_by_email, args: [:email], get?: true
      define :list_admins, action: :alphabetical
      define :get_admin, action: :read, get_by: [:id]
      define :add_admin_from_console, action: :add, args: [:email, :password, :current_password]

      define :reset_admin_password_from_console,
        action: :reset_password,
        args: [:password, :current_password]

      define :change_own_password,
        action: :change_password,
        args: [:password, :password_confirmation, :current_password]
    end

    resource LumenViae.Accounts.Token do
      define :list_sign_ins, action: :sign_ins
    end

    # The MCP server's sign-in (LumenViae.Accounts.OauthServer). No code
    # interface: the OAuth server alone reads and writes these.
    resource LumenViae.Accounts.OauthClient
    resource LumenViae.Accounts.OauthAuthorizationCode
    resource LumenViae.Accounts.OauthRefreshToken
    resource LumenViae.Accounts.OauthConsent
  end

  require Ash.Query

  alias LumenViae.Accounts.{OauthConsent, OauthRefreshToken}

  # The OAuth tables' policies let in only AshAuthentication, which this
  # context says the call belongs to.
  @as_oauth_server [context: %{private: %{ash_authentication?: true}}]

  @dev_admin_email "dev-admin@lumenviae.local"

  @doc """
  The email of the admin `priv/repo/seeds.exs` creates in development, and
  that `:skip_admin_auth` signs in as. Never created anywhere else.
  """
  def dev_admin_email, do: @dev_admin_email

  @doc """
  Adds an admin from the console with a generated password, as `opts[:actor]`,
  who must give their own `current_password`. Returns
  `{:ok, admin, password}`, the password shown once and stored only as its
  hash, or `{:error, error}`.
  """
  def add_admin(email, current_password, opts) do
    password = generate_password()

    with {:ok, admin} <- add_admin_from_console(email, password, current_password, %{}, opts) do
      {:ok, admin, password}
    end
  end

  @doc """
  Replaces another admin's password with a generated one, as `opts[:actor]`,
  who must give their own `current_password`. Every session the admin has
  is revoked. Returns `{:ok, admin, password}` or `{:error, error}`.
  """
  def reset_admin_password(admin, current_password, opts) do
    password = generate_password()

    with {:ok, admin} <-
           reset_admin_password_from_console(admin, password, current_password, %{}, opts) do
      {:ok, admin, password}
    end
  end

  @doc """
  When each admin last signed in, as `%{admin_id => DateTime}`, from the
  stored session tokens; an admin with none within the token lifetime
  (a week) is absent. Admin only.
  """
  def last_sign_ins(opts) do
    opts
    |> list_sign_ins!()
    |> Enum.reduce(%{}, fn token, acc ->
      case subject_id(token.subject) do
        nil -> acc
        id -> Map.put_new(acc, id, token.created_at)
      end
    end)
  end

  # "admin?id=<uuid>", as AshAuthentication names a subject.
  defp subject_id("admin?" <> query), do: URI.decode_query(query)["id"]
  defp subject_id(_other), do: nil

  @doc "Whether an admin's approval of an MCP client may be sent to this address."
  defdelegate known_redirect?(uri), to: LumenViae.Accounts.OauthClient.KnownRedirects, as: :known?

  @doc """
  Whether the MCP connection an access token was issued to still stands.
  `claims` are the token's. False once the client has disconnected, the
  admin's password has been replaced, or a stolen refresh token was caught.

  An access token is signed and good for an hour by itself, so `/mcp` asks
  this on every request (`LumenViaeWeb.Plugs.RequireLiveConnection`). A
  token from a client that took no refresh token has no chain to look up,
  and stands while the admin's approval of the client does.
  """
  def connection_live?(%{"chain_id" => chain_id}) do
    OauthRefreshToken
    |> Ash.Query.filter(chain_id == ^chain_id and is_nil(revoked_at))
    |> Ash.exists?(@as_oauth_server)
  end

  def connection_live?(%{"sub" => admin_id, "client_id" => client_id}) do
    OauthConsent
    |> Ash.Query.filter(user_id == ^admin_id and client_id == ^client_id)
    |> Ash.exists?(@as_oauth_server)
  end

  @doc """
  A password for a new admin or a reset: 24 random bytes, URL-safe Base64,
  so 32 characters with no ambiguity about where it ends when printed.
  """
  def generate_password do
    24 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
  end
end
