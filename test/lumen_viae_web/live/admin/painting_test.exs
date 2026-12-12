defmodule LumenViaeWeb.Live.Admin.PaintingTest do
  @moduledoc """
  The apps' paintings in the console: added by name, described, shown with
  a subject, taken down and found again on the Images page.
  """
  use LumenViaeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LumenViae.Rosary

  setup :sign_in_admin

  defp painting(name) do
    {:ok, painting} =
      Rosary.create_painting(
        %{name: name, image_alt: "A saint.", image_license: "cc0", image_artist: "Zurbaran"},
        actor: admin()
      )

    {:ok, painting} =
      Rosary.update_painting_artwork(
        painting,
        %{"image_key" => "paintings/#{name}/a.jpg", "image_width" => 900, "image_height" => 1200},
        actor: admin()
      )

    painting
  end

  test "a painting is added by name, and its page opens to upload it", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/admin/images/paintings/new")

    assert view
           |> form("form[phx-submit=create_painting]", painting: %{name: "Bad Name"})
           |> render_submit() =~ "lowercase"

    {:ok, page, html} =
      view
      |> form("form[phx-submit=create_painting]", painting: %{name: "saint_monica"})
      |> render_submit()
      |> follow_redirect(conn)

    assert html =~ "saint_monica added"
    assert has_element?(page, "#artwork-form")

    {:ok, _images, html} = live(conn, "/admin/images")
    assert html =~ "Waiting for a picture"
    assert html =~ "saint_monica"
  end

  test "it is shown with a subject, and taken off it", %{conn: conn} do
    {first, second} = {painting("first_one"), painting("second_one")}

    {:ok, _} =
      Rosary.assign_painting(%{subject: "topic:mass", painting_name: first.name}, actor: admin())

    {:ok, view, _html} = live(conn, "/admin/images/paintings/#{second.id}")

    html =
      view
      |> form("#assignment-form", assignment: %{subject: "topic:mass", caption: "At Mass"})
      |> render_submit()

    assert html =~ "not first_one"
    assert html =~ "At Mass"

    [assignment] = Rosary.list_painting_assignments!(actor: admin())
    assert assignment.painting_name == "second_one"

    view |> element("#assignment-#{assignment.id} button", "Take off") |> render_click()
    assert Rosary.list_painting_assignments!(actor: admin()) == []
  end

  test "its credit is edited, and an earlier one put back", %{conn: conn} do
    painting = painting("credited")
    {:ok, view, _html} = live(conn, "/admin/images/paintings/#{painting.id}")

    view
    |> form("form[phx-submit=update_artwork_meta]", artwork: %{image_artist: "Somebody"})
    |> render_submit()

    assert Rosary.get_painting!(painting.id, actor: admin()).image_artist == "Somebody"

    [_now, before | _] = Rosary.list_history(painting, actor: admin())
    render_click(view, "restore_version", %{"id" => before.id})
    assert Rosary.get_painting!(painting.id, actor: admin()).image_artist == "Zurbaran"
  end

  test "the Images page finds it by painter and takes it down", %{conn: conn} do
    painting = painting("findable")
    painting("other_one") |> Rosary.update_painting(%{image_artist: "Reni"}, actor: admin())

    {:ok, view, _html} = live(conn, "/admin/images?kind=painting")
    view |> form("#image-search", q: "zurb") |> render_change()
    assert has_element?(view, "#painting-painting-#{painting.id}")
    refute render(view) =~ "other_one"

    view |> element("#painting-painting-#{painting.id} button", "Remove") |> render_click()
    assert Rosary.get_painting!(painting.id, actor: admin()).image_key == nil
    assert [%{label: "findable"}] = Rosary.list_removed_artwork!(actor: admin())
  end
end
