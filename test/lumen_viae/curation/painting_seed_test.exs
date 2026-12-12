defmodule LumenViae.Curation.PaintingSeedTest do
  @moduledoc """
  The apps' paintings put in the bucket and then in the library, against
  `FakeAwsHttpClient`'s remembering bucket: nothing here can reach a real
  one. And the committed list itself: every painting servable, every
  subject known.
  """
  use LumenViae.DataCase, async: false

  import LumenViae.Test.EnvStub, only: [put_env: 3]

  alias LumenViae.Curation.ArtworkUpload
  alias LumenViae.Curation.PaintingSeed
  alias LumenViae.Rosary
  alias LumenViae.Rosary.Artwork
  alias LumenViae.Rosary.PaintingSubjects
  alias LumenViae.Test.FakeAwsHttpClient
  alias Vix.Vips.Operation

  setup do
    put_env(:ex_aws, :http_client, FakeAwsHttpClient)
    put_env(:ex_aws, :access_key_id, "test-key")
    put_env(:ex_aws, :secret_access_key, "test-secret")
    put_env(:lumen_viae, :fake_aws_test_pid, self())
    FakeAwsHttpClient.store!()

    source = Path.join(System.tmp_dir!(), "paintings-#{System.unique_integer([:positive])}")
    File.mkdir_p!(source)
    on_exit(fn -> File.rm_rf!(source) end)

    {:ok, image} = Operation.black(600, 800, bands: 3)
    {:ok, image} = Operation.copy(image, interpretation: :VIPS_INTERPRETATION_sRGB)
    {:ok, binary} = Operation.jpegsave_buffer(image)
    File.write!(Path.join(source, "one.jpg"), binary)

    {:ok, %{key: key}} =
      ArtworkUpload.prepare(binary, :painting, "seed_one", carried_by_app: true)

    manifest = %{
      "paintings" => [
        %{
          "name" => "seed_one",
          "file" => "one.jpg",
          "key" => key,
          "width" => 600,
          "height" => 800,
          "focal_x" => 0.5,
          "focal_y" => 0.2,
          "alt" => "A saint.",
          "title" => "Saint",
          "artist" => "Reni",
          "year" => nil,
          "source_url" => nil,
          "license" => "public_domain"
        }
      ],
      "assignments" => [
        %{
          "subject" => "topic:mass",
          "painting" => "seed_one",
          "focal_x" => nil,
          "focal_y" => nil,
          "caption" => "At Mass"
        }
      ]
    }

    %{source: source, manifest: manifest, key: key}
  end

  defp requests(acc \\ []) do
    receive do
      {:aws_request, method, _url, _body} -> requests([method | acc])
    after
      0 -> acc
    end
  end

  test "the list is one the library accepts whole" do
    %{"paintings" => paintings, "assignments" => assignments} = PaintingSeed.manifest()
    names = Enum.map(paintings, & &1["name"])

    assert length(paintings) == 112
    assert names == Enum.uniq(names)
    assert Enum.map(assignments, & &1["subject"]) |> Enum.uniq() |> length() == 328

    for painting <- paintings do
      assert painting["alt"] =~ ~r/\A[A-Z].+\.\z/, painting["name"]
      assert painting["license"] in Artwork.licenses(), painting["name"]
      assert painting["key"] =~ ~r"\Apaintings/#{painting["name"]}/[0-9a-f]{16}\.jpg\z"
    end

    for assignment <- assignments do
      assert PaintingSubjects.known?(assignment["subject"]), assignment["subject"]
      assert assignment["painting"] in names, assignment["subject"]
    end
  end

  test "a dry run reads the files and touches nothing", ctx do
    assert {:ok, [{:ok, line}]} =
             PaintingSeed.upload(ctx.source, manifest: ctx.manifest, dry_run: true)

    assert line =~ ctx.key
    assert requests() == []
  end

  test "a file other than the one listed stops the whole upload", ctx do
    File.write!(Path.join(ctx.source, "one.jpg"), "not a painting")

    assert {:error, ["seed_one: " <> _]} = PaintingSeed.upload(ctx.source, manifest: ctx.manifest)
    assert {:error, [missing]} = PaintingSeed.upload("/nowhere", manifest: ctx.manifest)
    assert missing =~ "cannot be read"
    assert requests() == []
  end

  test "the files go up once, and the library is filled once", ctx do
    opts = [manifest: ctx.manifest, actor: admin()]

    # No file in the bucket yet: neither the painting nor what it hangs over.
    assert [{:error, refused}, {:error, _}] = PaintingSeed.seed(opts)
    assert refused =~ "not in the bucket"
    assert Rosary.list_library_paintings!() == []

    assert {:ok, [{:ok, _}]} = PaintingSeed.upload(ctx.source, manifest: ctx.manifest)
    assert FakeAwsHttpClient.object_body(ctx.key)
    assert {:ok, [{:skipped, _}]} = PaintingSeed.upload(ctx.source, manifest: ctx.manifest)

    assert [{:ok, _}, {:ok, _}] = PaintingSeed.seed([dry_run: true] ++ opts)
    assert Rosary.list_library_paintings!() == []

    assert [{:ok, "seed_one"}, {:ok, "topic:mass"}] = PaintingSeed.seed(opts)
    assert [painting] = Rosary.list_library_paintings!(load: [:artwork])
    assert painting.artwork.url =~ ctx.key
    assert painting.image_variant_widths == [480]
    assert painting.image_focal_y == 0.2

    assert [%{painting_name: "seed_one", caption: "At Mass"}] =
             Rosary.list_painting_assignments!()

    # An edit made since is kept.
    {:ok, _} = Rosary.update_painting(painting, %{image_artist: "Guido Reni"}, actor: admin())
    assert [{:skipped, _}, {:skipped, _}] = PaintingSeed.seed(opts)
    assert [%{image_artist: "Guido Reni"}] = Rosary.list_library_paintings!()
  end
end
