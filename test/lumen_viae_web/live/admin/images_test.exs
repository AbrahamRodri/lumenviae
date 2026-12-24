defmodule LumenViaeWeb.Live.Admin.ImagesTest do
  @moduledoc """
  The Images screen: every painting served, a Remove that takes one down
  into Removed, and a Restore that puts it back.
  """
  use LumenViaeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LumenViae.Rosary

  setup %{conn: conn} do
    {:ok, set} =
      Rosary.create_meditation_set(
        %{name: "Images #{System.unique_integer([:positive])}", category: "glorious"},
        actor: admin()
      )

    {:ok, set} =
      Rosary.update_meditation_set_artwork(
        set,
        %{
          "image_key" => "sets/#{set.id}/0a1b2c3d4e5f6a7b.jpg",
          "image_width" => 1200,
          "image_height" => 1500,
          "image_alt" => "The Resurrection.",
          "image_license" => "public_domain"
        },
        actor: admin()
      )

    {:ok, conn: log_in_admin(conn), set: set}
  end

  test "removes a painting and restores it", %{conn: conn, set: set} do
    {:ok, view, html} = live(conn, "/admin/images")
    assert html =~ set.name
    assert has_element?(view, "#painting-meditation_set-#{set.id}")

    html =
      view
      |> element("#painting-meditation_set-#{set.id} button", "Remove")
      |> render_click()

    assert html =~ "Took down the painting on #{set.name}"
    refute has_element?(view, "#painting-meditation_set-#{set.id}")
    assert Rosary.get_meditation_set!(set.id, actor: admin()).image_key == nil

    [removed | _] = Rosary.list_removed_artwork!(actor: admin())
    assert removed.record_id == set.id

    view |> element("#removed-#{removed.id} button", "Restore") |> render_click()

    assert has_element?(view, "#painting-meditation_set-#{set.id}")
    assert Rosary.get_meditation_set!(set.id, actor: admin()).image_key == set.image_key
  end

  test "marks a painting to find a better one, lists it, and keeps it", %{conn: conn, set: set} do
    {:ok, view, _html} = live(conn, "/admin/images")

    html =
      view
      |> element("#painting-meditation_set-#{set.id} button", "Find better")
      |> render_click()

    assert html =~ "Marked the painting on #{set.name}"
    assert has_element?(view, "#painting-meditation_set-#{set.id}", "To replace")
    assert Rosary.get_meditation_set!(set.id, actor: admin()).image_key == set.image_key

    {:ok, view, _html} = live(conn, "/admin/images?kind=to_replace")
    assert has_element?(view, "#painting-meditation_set-#{set.id}")

    view
    |> element("#painting-meditation_set-#{set.id} button", "Keep it")
    |> render_click()

    refute has_element?(view, "#painting-meditation_set-#{set.id}")
    assert Rosary.paintings_to_replace(actor: admin()) |> Enum.all?(&(&1.id != set.id))
  end

  test "filters by kind", %{conn: conn, set: set} do
    {:ok, view, _html} = live(conn, "/admin/images?kind=author")
    refute has_element?(view, "#painting-meditation_set-#{set.id}")
  end
end
