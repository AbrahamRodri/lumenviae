defmodule LumenViaeWeb.McpSignInTest do
  @moduledoc """
  Connecting Claude to the MCP server: nobody gets in without an admin's
  approval, and a connection ends when the admin's password does.
  """
  use LumenViaeWeb.ConnCase, async: false

  import LumenViae.Test.EnvStub, only: [put_env: 3]

  alias LumenViae.Accounts
  alias LumenViae.Test.Mcp

  setup do
    put_env(:lumen_viae, :skip_admin_auth, false)
    :ok
  end

  describe "without an approval" do
    test "a call with no token is refused and told where to sign in" do
      conn = Mcp.request(nil, "tools/list")

      assert conn.status == 401
      assert [challenge] = get_resp_header(conn, "www-authenticate")
      assert challenge =~ "/.well-known/oauth-protected-resource"
    end

    test "a made-up token is refused" do
      assert Mcp.request("not-a-token", "tools/list").status == 401
    end

    test "a console session opens nothing", %{conn: conn} do
      conn = conn |> log_in_admin(admin_fixture()) |> post("/mcp", %{})
      assert conn.status == 401
    end
  end

  describe "connecting" do
    test "the metadata names the endpoints a client needs", %{conn: conn} do
      resource = conn |> get("/.well-known/oauth-protected-resource/mcp") |> json_response(200)
      assert resource["resource"] == LumenViaeWeb.Endpoint.url() <> "/mcp"

      server =
        build_conn() |> get("/.well-known/oauth-authorization-server") |> json_response(200)

      assert server["registration_endpoint"] =~ "/oauth/register"
      assert server["code_challenge_methods_supported"] == ["S256"]
    end

    test "security.txt is still served", %{conn: conn} do
      put_env(:lumen_viae, :security_contact, "security@example.org")
      assert conn |> get("/.well-known/security.txt") |> response(200) =~ "Contact:"
    end

    test "an approved client is let in" do
      %{"access_token" => token} = Mcp.connect(admin_fixture())
      assert %{"result" => _} = token |> Mcp.request("tools/list") |> json_response(200)
    end

    test "a visitor signs in first and comes back to approve", %{conn: conn} do
      admin = admin_fixture()
      %{"client_id" => client_id} = json_response(Mcp.register(), 201)
      {path, _verifier} = Mcp.authorize_path(client_id)

      conn = get(conn, path)
      assert redirected_to(conn) =~ "/admin/login"

      conn =
        conn
        |> recycle()
        |> post("/admin/auth/admin/password/sign_in", %{
          "admin" => %{"email" => to_string(admin.email), "password" => password()}
        })

      assert redirected_to(conn) == path
      refute get_session(conn, :return_to)

      page = conn |> recycle() |> get(path) |> html_response(200)
      assert page =~ "Connect Claude?"
      assert page =~ to_string(admin.email)
      assert page =~ "claude.ai"
    end

    test "Cancel hands out no code" do
      %{"client_id" => client_id} = json_response(Mcp.register(), 201)
      {path, _verifier} = Mcp.authorize_path(client_id)

      conn =
        build_conn() |> log_in_admin(admin_fixture()) |> get(path) |> Mcp.approve("deny")

      assert redirected_to(conn) =~ "error=access_denied"
      refute redirected_to(conn) =~ "code="
    end

    for uri <- [
          "https://claude.ai.example.com/callback",
          "https://example.com/callback",
          "https://claude.ai@example.com/callback",
          "https://claude.ai:8443/callback",
          "http://claude.ai/callback"
        ] do
      test "a client that would send the approval to #{uri} cannot register" do
        conn = Mcp.register(%{redirect_uris: [Mcp.callback_url(), unquote(uri)]})
        assert conn.status == 400
      end
    end

    test "Claude Code's local port may register" do
      assert Mcp.register(%{redirect_uris: ["http://localhost:53211/callback"]}).status == 201
    end
  end

  describe "asking for approval" do
    # A browser reads the host of the first as evil.example.
    for uri <- [
          "http://evil.example\\@localhost:53211/callback",
          "http://evil.example@localhost:53211/callback",
          "https://evil.example/callback"
        ] do
      test "an admin is never asked to send an approval to #{uri}" do
        %{"client_id" => client_id} =
          %{redirect_uris: ["http://localhost:53211/callback"]}
          |> Mcp.register()
          |> json_response(201)

        {path, _verifier} = Mcp.authorize_path(client_id, unquote(uri))
        conn = build_conn() |> log_in_admin(admin_fixture()) |> get(path)

        assert response(conn, 400) =~ "not Claude's"
      end
    end
  end

  test "registering is capped per address" do
    put_env(:lumen_viae, :oauth_registrations_per_ip, 1)
    # Earlier tests share this address, so the first call may already be over.
    Mcp.register()
    conn = Mcp.register()

    assert conn.status == 429
    assert [_seconds] = get_resp_header(conn, "retry-after")
  end

  describe "ending a connection" do
    test "a new password refuses the access and refresh tokens at once" do
      admin = admin_fixture()
      tokens = Mcp.connect(admin)
      assert Mcp.request(tokens["access_token"], "tools/list").status == 200

      {:ok, _} =
        Accounts.set_admin_password(admin, "another long password 4821", authorize?: false)

      assert Mcp.request(tokens["access_token"], "tools/list").status == 401

      refreshed =
        post(build_conn(), "/oauth/token", %{
          grant_type: "refresh_token",
          refresh_token: tokens["refresh_token"],
          client_id: tokens["client_id"]
        })

      assert refreshed.status == 400
    end

    test "another admin's connection is untouched" do
      %{"access_token" => token} = Mcp.connect(admin_fixture())

      {:ok, _} =
        Accounts.set_admin_password(admin_fixture(), "another long password 4821",
          authorize?: false
        )

      assert Mcp.request(token, "tools/list").status == 200
    end

    test "a client that disconnects is refused" do
      tokens = Mcp.connect(admin_fixture())

      post(build_conn(), "/oauth/revoke", %{
        token: tokens["refresh_token"],
        client_id: tokens["client_id"]
      })

      assert Mcp.request(tokens["access_token"], "tools/list").status == 401
    end
  end

  test "not even an admin reads or writes the connections" do
    for resource <- Ash.Domain.Info.resources(Accounts),
        resource |> Module.split() |> List.last() |> String.starts_with?("Oauth"),
        action <- Ash.Resource.Info.actions(resource) do
      refute Ash.can?({resource, action.name}, admin()), "#{inspect(resource)} #{action.name}"
    end
  end
end
