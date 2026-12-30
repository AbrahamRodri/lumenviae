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

  describe "a browser that sends what the page does not offer" do
    # The table's filter and sort events carry a column name from the
    # browser, so a signed-in admin can send one the page never drew.
    test "a filter or a sort on the password hash changes nothing", %{conn: conn, admin: admin} do
      other = LumenViae.Test.Admins.admin_fixture()

      {:ok, view, _html} =
        live(conn, "/admin/data?domain=Accounts&resource=Admin&action_type=read")

      listed = fn ->
        html = render_async(view)
        Enum.filter([admin, other], &(html =~ to_string(&1.email)))
      end

      assert listed.() == [admin, other]

      view |> element(~s([phx-click="toggle_filters"])) |> render_click()

      # No admin's hash holds this, so a filter that ran would empty the table.
      view
      |> element(~s(form[phx-change="filter_change"]))
      |> render_change(%{"filters" => %{"hashed_password" => "no hash holds this"}})

      assert listed.() == [admin, other]

      before_sort = render_async(view)

      view
      |> element(~s([phx-click="toggle_sort"][phx-value-key="email"]))
      |> render_click(%{"key" => "hashed_password"})

      assert render_async(view) == before_sort
    end

    # Signing in is rate limited at the login page. As a form here it would
    # be a second, unthrottled place to try an admin's password.
    test "the sign-in read is not on offer, by menu or by address", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/admin/data?domain=Accounts&resource=Admin&action_type=read")

      html = render_async(view)
      assert html =~ "alphabetical"
      refute html =~ "sign_in_with_password"
      refute html =~ "get_by_email"

      assert_raise AshAdmin.Errors.NotFound, fn ->
        live(
          conn,
          "/admin/data?domain=Accounts&resource=Admin&action_type=read&action=sign_in_with_password"
        )
      end
    end
  end
end
