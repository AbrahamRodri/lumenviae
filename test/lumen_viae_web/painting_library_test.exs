defmodule LumenViaeWeb.PaintingLibraryTest do
  @moduledoc """
  The website follows the console's painting library as the apps do: a
  newer picture under a painting's name replaces the website's own copy,
  the same picture leaves the copy in place, and a subject hung with
  another painting in the console shows that one.
  """
  use LumenViaeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LumenViae.Rosary
  alias LumenViaeWeb.PaintingLibrary

  @credit %{
    image_alt: "Our Lady spreads her mantle over the monks.",
    image_license: "public_domain",
    image_title: "The Virgin of the Carthusians",
    image_artist: "Zurbaran"
  }

  defp painting(name, digest) do
    {:ok, painting} = Rosary.create_painting(Map.put(@credit, :name, name), actor: admin())

    {:ok, painting} =
      Rosary.update_painting_artwork(
        painting,
        %{
          "image_key" => "paintings/#{name}/#{digest}.jpg",
          "image_width" => 2708,
          "image_height" => 2120,
          "image_variant_widths" => [480, 960]
        },
        actor: admin()
      )

    PaintingLibrary.reset()
    painting
  end

  test "a newer picture under a painting's name replaces the website's copy", %{conn: conn} do
    painting("mary_mother_of_mercy", "708c35043e2786bd")

    {:ok, _view, html} = live(conn, "/prayers/topics/our_lady")

    assert html =~ "paintings/mary_mother_of_mercy/708c35043e2786bd"
    refute html =~ "/images/paintings/mary_mother_of_mercy"
  end

  test "a chant's page follows the newer picture too", %{conn: conn} do
    painting("mary_mother_of_mercy", "708c35043e2786bd")

    {:ok, _view, html} = live(conn, "/chant/sub_tuum")

    assert html =~ "paintings/mary_mother_of_mercy/708c35043e2786bd"
  end

  test "the same picture as the website's copy leaves the copy in place", %{conn: conn} do
    painting("mary_mother_of_mercy", PaintingLibrary.app_digest("mary_mother_of_mercy"))

    {:ok, _view, html} = live(conn, "/prayers/topics/our_lady")

    assert html =~ "/images/paintings/mary_mother_of_mercy"
    assert PaintingLibrary.replaced("mary_mother_of_mercy") == nil
  end

  test "a prayer hung with another painting in the console shows it", %{conn: conn} do
    painting = painting("test_new_painting", "0123456789abcdef")

    {:ok, _} =
      Rosary.assign_painting(
        %{subject: "prayer:sub_tuum", painting_name: painting.name, focal_x: 0.3, focal_y: 0.7},
        actor: admin()
      )

    PaintingLibrary.reset()

    assert PaintingLibrary.assigned("prayer:sub_tuum") == {"test_new_painting", 0.3, 0.7}

    {:ok, _view, html} = live(conn, "/prayers/topics/our_lady")
    assert html =~ "paintings/test_new_painting/0123456789abcdef"
  end

  test "an unpublished painting is never drawn" do
    {:ok, _} = Rosary.create_painting(%{name: "test_unpublished"}, actor: admin())
    PaintingLibrary.reset()

    assert PaintingLibrary.replaced("test_unpublished") == nil
  end

  test "the credits page credits the newer picture", %{conn: conn} do
    painting("mary_mother_of_mercy", "708c35043e2786bd")

    titles = Enum.map(LumenViaeWeb.Live.Credits.Sources.site_paintings(), & &1.title)

    assert "The Virgin of the Carthusians" in titles
    _ = conn
  end

  test "a subject hung with a painting the website cannot draw keeps its own" do
    # The app carries this one; the website has no copy of it.
    name = "novena_undoer_of_knots"
    painting(name, PaintingLibrary.app_digest(name))

    {:ok, _} =
      Rosary.assign_painting(%{subject: "topic:our_lady", painting_name: name}, actor: admin())

    PaintingLibrary.reset()

    assert PaintingLibrary.assigned("topic:our_lady") == nil
  end

  test "a newer picture is credited under the mysteries' figure" do
    painting("joyful_annunciation", "708c35043e2786bd")

    html = render_component(&LumenViaeWeb.Components.MysteryPainting.figure/1, category: "joyful")

    assert html =~ "The Virgin of the Carthusians"
    assert html =~ "paintings/joyful_annunciation/708c35043e2786bd"
  end

  test "the Angelus keeps the Queen of Heaven's painting in Eastertide" do
    painting = painting("test_angelus_painting", "0123456789abcdef")

    {:ok, _} =
      Rosary.assign_painting(%{subject: "order:angelus", painting_name: painting.name},
        actor: admin()
      )

    PaintingLibrary.reset()
    angelus = %{id: "angelus"}

    assert {"test_angelus_painting", _, _} =
             LumenViaeWeb.Live.Prayers.Orders.painting(angelus, ~D[2026-12-24])

    assert {"easter_appears_to_mary", _, _} =
             LumenViaeWeb.Live.Prayers.Orders.painting(angelus, ~D[2027-04-04])
  end

  test "the home page's arch keeps its own crop while the console hangs the site's painting" do
    painting("glorious_resurrection", PaintingLibrary.app_digest("glorious_resurrection"))

    {:ok, _} =
      Rosary.assign_painting(
        %{
          subject: "category:glorious",
          painting_name: "glorious_resurrection",
          focal_x: 0.5,
          focal_y: 0.22
        },
        actor: admin()
      )

    PaintingLibrary.reset()
    picture = &LumenViaeWeb.Components.MysteryPainting.picture/1
    hero = [category: "glorious", sizes: "92vw", style: "object-position: 50.0% 0.0%"]

    arch = render_component(picture, Keyword.put(hero, :own_crop, true))
    assert arch =~ "object-position: 50.0% 0.0%"
    refute arch =~ "22.0%"

    assert render_component(picture, hero) =~ "object-position: 50.0% 22.0%"
  end

  test "the arch takes the console's framing for another painting hung there" do
    painting = painting("test_new_painting", "0123456789abcdef")

    {:ok, _} =
      Rosary.assign_painting(
        %{subject: "category:glorious", painting_name: painting.name, focal_x: 0.3, focal_y: 0.7},
        actor: admin()
      )

    PaintingLibrary.reset()

    html =
      render_component(&LumenViaeWeb.Components.MysteryPainting.picture/1,
        category: "glorious",
        sizes: "92vw",
        style: "object-position: 50.0% 0.0%",
        own_crop: true
      )

    assert html =~ "object-position: 30.0% 70.0%"
  end
end
