defmodule LumenViaeWeb.JsonApi.RosaryContentMysteriesTest do
  @moduledoc """
  What a client reads of the mysteries over the APIs: the `mysteries`,
  `categories` and `verses` sections of `GET /api/v2/rosary-content` and
  GraphQL's `rosaryContent`, and the fields `GET /api/v2/mysteries` gained.
  v1's `GET /api/mysteries` does not change.

  In the `:real_mysteries` group: it inserts the real mystery keys (`joyful_1`...), which other
  modules of the group insert too.
  """
  use LumenViaeWeb.ConnCase, async: true, group: :real_mysteries

  import LumenViaeWeb.JsonApiHelpers

  alias LumenViae.Rosary
  alias LumenViae.Rosary.Categories

  setup do
    {:ok, _} =
      Rosary.create_mystery(
        %{
          name: "The Annunciation",
          category: "joyful",
          order: 1,
          fruit: "Humility",
          key_verse:
            "Behold thou shalt conceive in thy womb, and shalt bring forth a son; and thou shalt call his name Jesus.",
          key_verse_reference: "Luke 1:31"
        },
        actor: admin()
      )

    :ok
  end

  test "the three sections come when asked for", %{conn: conn} do
    attributes =
      conn
      |> get_v2("/rosary-content?fields[rosary_content]=mysteries,categories,verses")
      |> v2_response(200)
      |> get_in(["data", "attributes"])

    assert Map.keys(attributes) |> Enum.sort() == ~w(categories mysteries verses)

    assert [
             %{
               "key" => "joyful_1",
               "category" => "joyful",
               "order" => 1,
               "name" => "The Annunciation",
               "fruit" => "Humility",
               "key_verse_reference" => "Luke 1:31",
               "announcement" => "The First Joyful Mystery: The Annunciation"
             } = mystery
           ] = attributes["mysteries"]

    assert Map.keys(mystery) |> Enum.sort() ==
             ~w(announcement artwork category description fruit key key_verse key_verse_reference name order scripture_reference)

    assert Enum.map(attributes["categories"], & &1["slug"]) == Categories.slugs()

    assert %{
             "slug" => "seven_sorrows",
             "mystery_labels" => ["The First Sorrow of Mary" | _],
             "hail_marys" => 7,
             "fatima_prayer" => false,
             "graces" => [_, _, _, _, _, _, _]
           } = List.last(attributes["categories"])

    assert length(attributes["verses"]) == 27

    assert %{"key" => "joyful_1", "verses" => [%{"bead" => 1, "reference" => "Luke 1:26"} | _]} =
             hd(attributes["verses"])
  end

  test "GET /api/v2/mysteries carries the key, the fruit and the key verse", %{conn: conn} do
    [mystery] =
      conn |> get_v2("/mysteries") |> v2_response(200) |> Map.fetch!("data")

    assert %{
             "key" => "joyful_1",
             "fruit" => "Humility",
             "key_verse_reference" => "Luke 1:31"
           } = mystery["attributes"]
  end

  test "a mystery's painting is null until published, on v2 and in the section", %{conn: conn} do
    [mystery] = conn |> get_v2("/mysteries") |> v2_response(200) |> Map.fetch!("data")
    assert Map.fetch!(mystery["attributes"], "artwork") == nil

    [served] =
      conn
      |> get_v2("/rosary-content?fields[rosary_content]=mysteries")
      |> v2_response(200)
      |> get_in(["data", "attributes", "mysteries"])

    assert Map.fetch!(served, "artwork") == nil
  end

  test "each category names its card's painting and crop", %{conn: conn} do
    categories =
      conn
      |> get_v2("/rosary-content?fields[rosary_content]=categories")
      |> v2_response(200)
      |> get_in(["data", "attributes", "categories"])

    assert %{
             "card_mystery_key" => "glorious_1",
             "card_focal_x" => 0.5,
             "card_focal_y" => 0.22,
             "card_artwork" => nil
           } = Enum.find(categories, &(&1["slug"] == "glorious"))

    assert %{"card_mystery_key" => nil, "card_artwork" => nil} =
             Enum.find(categories, &(&1["slug"] == "seven_sorrows"))
  end

  test "v1's GET /api/mysteries is as it was", %{conn: conn} do
    [mystery] = conn |> get("/api/mysteries") |> json_response(200) |> Map.fetch!("data")

    refute Map.has_key?(mystery, "key")
    refute Map.has_key?(mystery, "fruit")
    refute Map.has_key?(mystery, "key_verse")
    refute Map.has_key?(mystery, "artwork")
    refute Map.has_key?(mystery, "image_key")
  end

  test "GraphQL serves the same sections", %{conn: conn} do
    body =
      LumenViaeWeb.GraphqlHelpers.graphql(conn, """
      { rosaryContent {
          mysteries { key fruit keyVerse keyVerseReference announcement }
          categories { slug hailMarys fatimaPrayer graces mysteryLabels }
          verses { key verses { bead reference text } }
      } }
      """)

    refute body["errors"]
    content = get_in(body, ["data", "rosaryContent"])

    assert [%{"key" => "joyful_1", "fruit" => "Humility", "keyVerseReference" => "Luke 1:31"}] =
             content["mysteries"]

    assert length(content["categories"]) == 5
    assert content["verses"] |> Enum.flat_map(& &1["verses"]) |> length() == 249
  end

  describe "lang" do
    @sections "fields[rosary_content]=version,mysteries,categories"

    defp sections(query) do
      build_conn()
      |> get_v2("/rosary-content?" <> @sections <> query)
      |> v2_response(200)
      |> get_in(["data", "attributes"])
    end

    test "missing, en or unknown: the English names and fruits, as before" do
      english = sections("")

      for query <- ["&lang=en", "&lang=fr"], do: assert(sections(query) == english, query)

      assert [%{"name" => "The Annunciation", "fruit" => "Humility"}] = english["mysteries"]
      assert %{"name" => "Joyful"} = Enum.find(english["categories"], &(&1["slug"] == "joyful"))
    end

    test "es: the Spanish name and fruit, and the rest of the mystery in English" do
      spanish = sections("&lang=es")
      english = sections("")

      assert [
               %{
                 "key" => "joyful_1",
                 "name" => "La encarnación del Hijo de Dios",
                 "fruit" => "Humildad",
                 "announcement" => "The First Joyful Mystery: The Annunciation",
                 "key_verse_reference" => "Luke 1:31"
               } = mystery
             ] = spanish["mysteries"]

      [english_mystery] = english["mysteries"]
      assert Map.drop(mystery, ~w(name fruit)) == Map.drop(english_mystery, ~w(name fruit))

      refute spanish["version"] == english["version"]
    end

    test "es: every set's name and devotion title in Spanish; every other field as before" do
      spanish = sections("&lang=es")["categories"]
      english = sections("")["categories"]

      assert %{"name" => "Gozosos", "devotion_title" => "Misterios gozosos"} =
               Enum.find(spanish, &(&1["slug"] == "joyful"))

      assert %{"name" => "Siete Dolores", "devotion_title" => "Los siete dolores de María"} =
               Enum.find(spanish, &(&1["slug"] == "seven_sorrows"))

      for {es, en} <- Enum.zip(spanish, english) do
        assert Map.drop(es, ~w(name devotion_title)) == Map.drop(en, ~w(name devotion_title))
      end
    end

    test "GraphQL: rosaryContent(lang: \"es\") names the mysteries and sets in Spanish", %{
      conn: conn
    } do
      body =
        LumenViaeWeb.GraphqlHelpers.graphql(conn, """
        { rosaryContent(lang: "es") {
            mysteries { key name fruit }
            categories { slug name devotionTitle }
        } }
        """)

      refute body["errors"]
      content = get_in(body, ["data", "rosaryContent"])

      assert [%{"name" => "La encarnación del Hijo de Dios", "fruit" => "Humildad"}] =
               content["mysteries"]

      assert %{"name" => "Gozosos"} = Enum.find(content["categories"], &(&1["slug"] == "joyful"))
    end
  end
end
