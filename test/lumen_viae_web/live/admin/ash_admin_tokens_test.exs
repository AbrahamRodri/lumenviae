defmodule LumenViaeWeb.Live.Admin.AshAdminTokensTest do
  @moduledoc """
  AshAdmin's data browser shows an admin the stored sessions as the
  `:sign_ins` read does, who and when, with no column for anything else:
  a column there has a filter box and a sort arrow, and a filter on a
  column the read leaves out would tell what it holds.
  """
  use LumenViaeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import LumenViae.Test.EnvStub, only: [put_env: 3]

  @tokens "/admin/data?domain=Accounts&resource=Token"

  setup do
    put_env(:lumen_viae, :skip_admin_auth, false)
    :ok
  end

  setup :sign_in_admin

  defp sortable_columns(html) do
    ~r/phx-click="toggle_sort" phx-value-key="([^"]+)"/
    |> Regex.scan(html)
    |> Enum.map(&List.last/1)
  end

  test "the sessions table has who and when, and no other column", %{conn: conn, admin: admin} do
    {:ok, view, _html} = live(conn, @tokens)
    html = render_async(view)

    assert html =~ to_string(admin.id)
    assert sortable_columns(html) == ["subject", "created_at"]
  end

  # The filter event carries a column name from the browser, so a
  # signed-in admin can send one the page never drew.
  test "a filter on a column the table does not have changes nothing", %{conn: conn, admin: admin} do
    {:ok, view, _html} = live(conn, @tokens)
    assert render_async(view) =~ to_string(admin.id)

    view |> element(~s([phx-click="toggle_filters"])) |> render_click()

    # No stored session matches these, so a filter that ran would empty the table.
    view
    |> element(~s(form[phx-change="filter_change"]))
    |> render_change(%{"filters" => %{"jti" => "no such id", "purpose" => "no such purpose"}})

    assert render_async(view) =~ to_string(admin.id)
  end

  test "only the sign-in list can be opened", %{conn: conn} do
    assert_raise AshAdmin.Errors.NotFound, fn ->
      live(conn, @tokens <> "&action_type=read&action=read")
    end
  end

  # Storing, revoking and expunging tokens are AshAuthentication's alone.
  # The policies refuse them to an admin, so a link to one could only fail.
  test "the page offers no way to store, revoke or delete a session", %{conn: conn} do
    {:ok, view, _html} = live(conn, @tokens)
    html = render_async(view)

    for action <-
          ~w(store_token revoke_token revoke_jti revoke_all_stored_for_subject expunge_expired revoked?) do
      refute html =~ "action=#{action}"
    end

    refute html =~ "action_type=create"
    refute html =~ "action_type=update"
    refute html =~ "action_type=destroy"

    # By address there is no such action to open: no form, and no error.
    for {type, action} <- [
          {"create", "store_token"},
          {"update", "revoke_all_stored_for_subject"},
          {"destroy", "expunge_expired"},
          {"action", "revoked?"}
        ] do
      {:ok, addressed, _html} = live(conn, @tokens <> "&action_type=#{type}&action=#{action}")
      refute render_async(addressed) =~ "<form"
    end
  end
end
