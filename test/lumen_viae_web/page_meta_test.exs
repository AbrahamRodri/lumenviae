defmodule LumenViaeWeb.PageMetaTest do
  @moduledoc """
  What every public page says about itself in its `<head>`, in the first
  response a crawler or a link preview reads: a title and description of its
  own, a canonical address with no query string, a preview image with its
  size, and structured data that claims no more than the page is.

  In the `:real_mysteries` group because it seeds the real mysteries, which have fixed
  (category, order) keys: the group's modules run one at a time, beside
  every other async module.
  """
  use LumenViaeWeb.ConnCase, async: true, group: :real_mysteries

  alias LumenViae.Rosary
  alias LumenViae.Rosary.Categories
  alias LumenViae.Test.Mysteries
  alias LumenViaeWeb.Components.MysteryPainting
  alias LumenViaeWeb.Live.Chants.{Library, Occasions}
  alias LumenViaeWeb.Live.Hours.CanonicalHours
  alias LumenViaeWeb.Live.Prayers.{Book, Orders}
  alias LumenViaeWeb.PageMeta

  @site "https://www.lumenviae.org"

  setup do
    mysteries = Mysteries.seed_app_mysteries()
    %{mysteries: mysteries}
  end

  # A visible set praying the Joyful Mysteries from the third on, with the
  # real mysteries, so its first mystery has a painting of its own.
  defp joyful_set(mysteries, attrs \\ %{}) do
    {:ok, set} =
      Rosary.create_meditation_set(
        Map.merge(%{name: "A Set For Meta", category: "joyful"}, attrs),
        actor: admin()
      )

    for order <- [3, 4] do
      mystery = Enum.find(mysteries, &(&1.category == "joyful" and &1.order == order))

      {:ok, meditation} =
        Rosary.create_meditation(
          %{content: "A meditation.", author: "St. Bernard of Clairvaux", mystery_id: mystery.id},
          actor: admin()
        )

      {:ok, _} =
        Rosary.add_meditation_to_set(set.id, meditation.id, order, actor: admin())
    end

    set
  end

  defp page(conn, path) do
    conn |> get(path) |> html_response(200) |> Floki.parse_document!()
  end

  defp content(doc, selector) do
    case doc |> Floki.find(selector) |> Floki.attribute("content") do
      [value] -> value
      other -> flunk("expected one #{selector}, found #{inspect(other)}")
    end
  end

  defp title(doc), do: doc |> Floki.find("head title") |> Floki.text()

  defp canonical(doc) do
    [href] = doc |> Floki.find(~s(link[rel="canonical"])) |> Floki.attribute("href")
    href
  end

  defp json_ld(doc) do
    doc
    |> Floki.find(~s(script[type="application/ld+json"]))
    |> Enum.map(&(&1 |> Floki.text(js: true) |> Jason.decode!()))
  end

  defp types(doc), do: doc |> json_ld() |> Enum.map(& &1["@type"])

  defp breadcrumb_names(doc) do
    [list] = Enum.filter(json_ld(doc), &(&1["@type"] == "BreadcrumbList"))
    Enum.map(list["itemListElement"], & &1["name"])
  end

  describe "every public page" do
    test "has a title and description of its own, a canonical link and a preview", %{
      conn: conn,
      mysteries: mysteries
    } do
      set = joyful_set(mysteries)

      paths =
        [
          "/",
          "/mysteries",
          "/privacy-policy",
          "/credits",
          "/app",
          "/meditation-sets/#{set.id}/pray"
        ] ++
          Enum.map(Categories.slugs(), &"/mysteries/#{&1}") ++
          Enum.map(Categories.slugs(), &"/mysteries/#{&1}/pray")

      pages =
        for path <- paths do
          doc = page(conn, path)
          description = content(doc, ~s(meta[name="description"]))

          assert String.length(description) in 40..160,
                 "#{path}: description is #{String.length(description)} characters"

          assert content(doc, ~s(meta[property="og:description"])) == description
          assert content(doc, ~s(meta[name="twitter:description"])) == description

          assert title(doc) =~ " | Lumen Viae"
          assert content(doc, ~s(meta[property="og:title"])) != ""

          assert content(doc, ~s(meta[property="og:title"])) ==
                   content(doc, ~s(meta[name="twitter:title"]))

          assert content(doc, ~s(meta[property="og:type"])) == "website"
          assert content(doc, ~s(meta[property="og:site_name"])) == "Lumen Viae"

          assert canonical(doc) == @site <> path
          assert content(doc, ~s(meta[property="og:url"])) == @site <> path

          image = content(doc, ~s(meta[property="og:image"]))

          assert String.starts_with?(image, @site <> "/images/") or
                   image == @site <> "/og-image.png"

          assert content(doc, ~s(meta[name="twitter:image"])) == image
          assert String.to_integer(content(doc, ~s(meta[property="og:image:width"]))) > 0
          assert String.to_integer(content(doc, ~s(meta[property="og:image:height"]))) > 0
          assert content(doc, ~s(meta[property="og:image:alt"])) != ""

          {path, title(doc), description}
        end

      titles = Enum.map(pages, &elem(&1, 1))
      descriptions = Enum.map(pages, &elem(&1, 2))

      assert titles == Enum.uniq(titles)
      assert descriptions == Enum.uniq(descriptions)
    end

    test "carries no rating, review or search action in its structured data", %{
      conn: conn,
      mysteries: mysteries
    } do
      set = joyful_set(mysteries)

      for path <- [
            "/",
            "/mysteries/joyful",
            "/mysteries/joyful/pray",
            "/meditation-sets/#{set.id}/pray"
          ] do
        html = conn |> get(path) |> html_response(200)

        for forbidden <- ["aggregateRating", "Review", "Rating", "SearchAction"] do
          json = html |> Floki.parse_document!() |> json_ld() |> Jason.encode!()
          refute json =~ forbidden, "#{path} claims #{forbidden}"
        end
      end
    end
  end

  describe "the home page" do
    test "has the site's share card as its preview, and is a WebSite", %{conn: conn} do
      doc = page(conn, "/")

      assert content(doc, ~s(meta[property="og:image"])) == @site <> "/og-image.png"
      assert content(doc, ~s(meta[property="og:image:width"])) == "1200"
      assert content(doc, ~s(meta[property="og:image:height"])) == "630"
      assert content(doc, ~s(meta[property="og:image:alt"])) =~ "Lumen Viae"
      assert content(doc, ~s(meta[name="twitter:card"])) == "summary_large_image"

      assert types(doc) == ["WebSite", "Organization"]
      [site, organization] = json_ld(doc)
      assert site["name"] == "Lumen Viae"
      assert site["url"] == @site <> "/"

      assert organization["name"] == "Lumen Viae"
      assert organization["logo"] == @site <> "/icon-512.png"
      assert organization["sameAs"] == [PageMeta.app_store_url()]
    end

    test "links a PNG icon beside the svg and ico", %{conn: conn} do
      doc = page(conn, "/")

      assert doc |> Floki.find(~s(link[rel="icon"][type="image/png"])) |> Floki.attribute("href") ==
               ["/icon-192.png"]
    end
  end

  describe "the app page" do
    test "is the iPhone app, free, installed from the App Store", %{conn: conn} do
      doc = page(conn, "/app")

      [app] = Enum.filter(json_ld(doc), &(&1["@type"] == "MobileApplication"))
      assert app["operatingSystem"] == "iOS"
      assert app["installUrl"] == PageMeta.app_store_url()
      assert app["offers"]["price"] == "0"
      refute Map.has_key?(app, "aggregateRating")
    end
  end

  describe "the Scripture and privacy pages" do
    test "say what they are", %{conn: conn} do
      scripture = page(conn, "/mysteries")
      assert title(scripture) =~ "Scripture"
      assert content(scripture, ~s(meta[name="description"])) =~ "Douay-Rheims"
      assert types(scripture) == []

      privacy = page(conn, "/privacy-policy")
      assert title(privacy) =~ "Privacy Policy"
      assert content(privacy, ~s(meta[name="description"])) =~ "information"
    end
  end

  describe "a category page" do
    for category <- Categories.slugs() do
      test "#{category} names itself and previews with its painting", %{conn: conn} do
        category = unquote(category)
        doc = page(conn, "/mysteries/#{category}")

        assert title(doc) =~ PageMeta.category_title(category)
        assert content(doc, ~s(meta[name="description"])) =~ "Pray"

        image = PageMeta.category_image(category)
        assert content(doc, ~s(meta[property="og:image"])) == image.url
        assert content(doc, ~s(meta[property="og:image:width"])) == to_string(image.width)
        assert content(doc, ~s(meta[property="og:image:height"])) == to_string(image.height)
        assert String.ends_with?(image.url, ".jpg")

        assert breadcrumb_names(doc) == ["Home", PageMeta.category_title(category)]
      end
    end

    test "a painting is shared as its wide card, so chats show it large", %{conn: conn} do
      doc = page(conn, "/mysteries/joyful")
      assert content(doc, ~s(meta[name="twitter:card"])) == "summary_large_image"

      assert content(doc, ~s(meta[property="og:image"])) =~
               "/images/paintings/joyful_annunciation-share.jpg"
    end

    test "strips the filter's query string from the canonical link", %{conn: conn} do
      doc = page(conn, "/mysteries/joyful?kind=meditation&narrated=true")

      assert canonical(doc) == @site <> "/mysteries/joyful"
      assert content(doc, ~s(meta[property="og:url"])) == @site <> "/mysteries/joyful"
    end
  end

  describe "a set's prayer page" do
    test "names the set, its author and its mysteries, and previews its first mystery", %{
      conn: conn,
      mysteries: mysteries
    } do
      set = joyful_set(mysteries)
      doc = page(conn, "/meditation-sets/#{set.id}/pray")

      assert title(doc) =~ "A Set For Meta"
      assert title(doc) =~ "Joyful Mysteries"

      description = content(doc, ~s(meta[name="description"]))
      assert description =~ "A Set For Meta"
      assert description =~ "St. Bernard of Clairvaux"
      assert description =~ "the Nativity"
      assert description =~ "the Presentation"
      refute description =~ "the Annunciation"

      image = MysteryPainting.for_mystery("joyful_3")
      assert content(doc, ~s(meta[property="og:image"])) == @site <> image.share.src
      assert content(doc, ~s(meta[property="og:image:width"])) == to_string(image.share.width)
      assert content(doc, ~s(meta[property="og:image:height"])) == to_string(image.share.height)
      assert content(doc, ~s(meta[property="og:image:alt"])) == image.alt

      assert breadcrumb_names(doc) == ["Home", "The Joyful Mysteries", "A Set For Meta"]
    end

    test "strips the place in the Rosary from the canonical link", %{
      conn: conn,
      mysteries: mysteries
    } do
      set = joyful_set(mysteries)
      doc = page(conn, "/meditation-sets/#{set.id}/pray?mystery=1&count=screen&voice=x")

      assert canonical(doc) == @site <> "/meditation-sets/#{set.id}/pray"
    end

    test "does not say 'by' the set's own name twice when the set is named for its author", %{
      conn: conn,
      mysteries: mysteries
    } do
      set =
        joyful_set(mysteries, %{
          name: "Blessed Fulton J. Sheen",
          author: "Blessed Fulton J. Sheen"
        })

      doc = page(conn, "/meditation-sets/#{set.id}/pray")

      description = content(doc, ~s(meta[name="description"]))
      assert description =~ "meditations by Blessed Fulton J. Sheen"
      refute description =~ "Sheen, meditations by"
    end

    test "cuts a long description to fit, and escapes a hostile name", %{
      conn: conn,
      mysteries: mysteries
    } do
      name = "</script><script>alert(1)</script> " <> String.duplicate("Long Name ", 20)
      set = joyful_set(mysteries, %{name: name})

      html = conn |> get("/meditation-sets/#{set.id}/pray") |> html_response(200)
      doc = Floki.parse_document!(html)

      assert String.length(content(doc, ~s(meta[name="description"]))) <=
               PageMeta.max_description()

      # The name reaches the structured data, and cannot close its script tag.
      refute html =~ "</script><script>alert(1)"
      assert Enum.any?(breadcrumb_names(doc), &(&1 == name))
    end
  end

  describe "a category's prayer page, without a set" do
    test "names the devotion and previews its first mystery", %{conn: conn} do
      doc = page(conn, "/mysteries/sorrowful/pray?form=scripture")

      assert title(doc) =~ "Pray the Sorrowful Mysteries"
      assert content(doc, ~s(meta[name="description"])) =~ "Sorrowful Mysteries"

      image = MysteryPainting.for_mystery("sorrowful_1")
      assert content(doc, ~s(meta[property="og:image"])) == @site <> image.share.src

      assert canonical(doc) == @site <> "/mysteries/sorrowful/pray"

      assert breadcrumb_names(doc) == [
               "Home",
               "The Sorrowful Mysteries",
               "Pray the Sorrowful Mysteries"
             ]
    end
  end

  describe "the Prayers, Chant and Hours pages" do
    # Each page's link preview is its own painting's preview JPEG, the
    # painting the page hangs at its head.
    test "preview with the painting they hang", %{conn: conn} do
      book = Book.load(nil)
      library = Library.load(nil)
      today = Date.utc_today()
      before_mass = Orders.order(book, "before_mass")
      chant = Library.chant(library, "salve_regina_simple")
      hour = CanonicalHours.present(CanonicalHours.server_now().hour)

      pages = [
        {"/prayers/topics/mass", Book.topic_painting("mass")},
        {"/prayers/orders/before_mass", Orders.page_painting(before_mass, today)},
        {"/chant/sections/ourLady", Library.shelf(library, "ourLady").painting},
        {"/chant/sets/before_bed", Occasions.painting(Occasions.occasion(library, "before_bed"))},
        {"/chant/salve_regina_simple", Library.painting(chant)},
        {"/hours", hour.painting}
      ]

      for {path, {name, _x, _y}} <- pages do
        doc = page(conn, path)
        painting = MysteryPainting.for_name(name)

        assert content(doc, ~s(meta[property="og:image"])) ==
                 @site <> "/images/paintings/#{name}-share.jpg",
               path

        assert content(doc, ~s(meta[property="og:image:width"])) ==
                 to_string(painting.share.width)

        assert content(doc, ~s(meta[property="og:image:height"])) ==
                 to_string(painting.share.height)

        assert content(doc, ~s(meta[property="og:image:alt"])) == painting.alt
        assert File.exists?(Path.join("priv/static", painting.share.src)), path
      end
    end
  end

  describe "a prayer's page" do
    test "previews the painting its card hangs", %{conn: conn} do
      doc = page(conn, "/prayers/o_antiphons")

      assert content(doc, ~s(meta[property="og:image"])) ==
               @site <> "/images/paintings/psalm_king_david-share.jpg"

      assert content(doc, ~s(meta[name="twitter:card"])) == "summary_large_image"
    end

    test "a novena previews its own art: a painting, or a card cut from its public-domain art",
         %{conn: conn} do
      doc = page(conn, "/prayers/st_jude_novena")

      assert content(doc, ~s(meta[property="og:image"])) =~
               "/images/paintings/saint_jude-share.jpg"

      doc = page(conn, "/prayers/our_lady_of_guadalupe_novena")

      assert content(doc, ~s(meta[property="og:image"])) ==
               @site <> "/images/novenas/our_lady_of_guadalupe_novena-share.jpg"

      assert content(doc, ~s(meta[property="og:image:alt"])) =~ "tilma"
      assert File.exists?("priv/static/images/novenas/our_lady_of_guadalupe_novena-share.jpg")
    end

    test "a novena whose art is not public domain keeps the site's own image", %{conn: conn} do
      for id <- ~w(st_therese_novena our_mother_of_perpetual_help_novena) do
        doc = page(conn, "/prayers/#{id}")
        assert content(doc, ~s(meta[property="og:image"])) == @site <> "/og-image.png", id
      end
    end
  end

  describe "PageMeta" do
    test "clamp/1 leaves a short description alone and cuts a long one at a word" do
      assert PageMeta.clamp("  Short.  ") == "Short."

      long = String.duplicate("word ", 60)
      clamped = PageMeta.clamp(long)

      assert String.length(clamped) <= PageMeta.max_description()
      assert String.ends_with?(clamped, "word...")
    end

    test "every category's description fits" do
      for category <- Categories.slugs() do
        names = Enum.map(1..Categories.mystery_count(category), &"The Mystery Number #{&1}")
        opts = PageMeta.pray_category(category, names)

        assert String.length(opts[:description]) <= PageMeta.max_description()
      end
    end

    test "card/1 is the large card for a wide image and the small one for a tall one" do
      assert PageMeta.card(%{width: 1200, height: 410}) == "summary_large_image"
      assert PageMeta.card(%{width: 800, height: 1121}) == "summary"
    end

    test "painting_image/1 is nil for a mystery with no painting" do
      assert PageMeta.painting_image("joyful_1005") == nil
      assert PageMeta.painting_image(nil) == nil
    end

    test "a preview is the painting's JPEG, never its WebP" do
      image = PageMeta.painting_image("sorrowful_1")

      assert image.url =~ "/images/paintings/sorrowful_agony-share.jpg"
      assert image.alt =~ "Christ in Gethsemane"
    end

    test "every painting has its wide share card, 600 to 1200 pixels at 1.91:1" do
      manifest =
        "priv/static/images/paintings/manifest.json" |> File.read!() |> Jason.decode!()

      for %{"name" => name, "share" => [w, h]} <- manifest["paintings"] do
        assert File.exists?("priv/static/images/paintings/#{name}-share.jpg"), name
        assert w in 600..1200 and abs(w / h - 1200 / 630) < 0.01, name
      end
    end
  end
end
