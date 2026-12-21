defmodule LumenViaeWeb.Live.Admin.AshAdminAdminsTest do
  @moduledoc """
  AshAdmin's data browser lists admins without their password hash, which
  is left out of every read that is not AshAuthentication's own.
  """
  use LumenViaeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import LumenViae.Test.EnvStub, only: [put_env: 3]

  setup do
    put_env(:lumen_viae, :skip_admin_auth, false)
    :ok
  end

  setup :sign_in_admin

  test "the admins table renders, with no hash in it", %{conn: conn, admin: admin} do
    {:ok, _view, html} =
      live(conn, "/admin/data?domain=Accounts&resource=Admin&action_type=read")

    assert html =~ to_string(admin.email)
    refute html =~ "$2b$"
  end

  # A column there has a filter box and a sort arrow, and what matches a
  # filter on the hash would give it away a piece at a time.
  test "the admins table has no password hash column to filter or sort by", %{conn: conn} do
    {:ok, view, _html} =
      live(conn, "/admin/data?domain=Accounts&resource=Admin&action_type=read")

    html = render_async(view)

    assert html =~ "Email"
    refute html =~ "Hashed Password"
  end
end
