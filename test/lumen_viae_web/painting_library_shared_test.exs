defmodule LumenViaeWeb.PaintingLibrarySharedTest do
  @moduledoc """
  The table every page reads in production: one read of the library is
  shared until it is a minute old, and a painting taken out of the library
  leaves the table at the next read.
  """
  # Not async: it turns on the shared table, which every process reads.
  use LumenViae.DataCase, async: false

  alias LumenViae.Rosary
  alias LumenViaeWeb.PaintingLibrary

  setup do
    Application.put_env(:lumen_viae, :painting_library_ttl_ms, 60_000)
    PaintingLibrary.reset()
    Ecto.Adapters.SQL.Sandbox.allow(LumenViae.Repo, self(), Process.whereis(PaintingLibrary))

    on_exit(fn ->
      Application.put_env(:lumen_viae, :painting_library_ttl_ms, 0)
      PaintingLibrary.reset()
    end)
  end

  test "a read is shared, and a newer read drops what the library no longer holds" do
    {:ok, painting} =
      Rosary.create_painting(
        %{
          name: "shared_test_painting",
          image_alt: "A test painting.",
          image_license: "public_domain",
          image_title: "A test",
          image_artist: "Nobody"
        },
        actor: admin()
      )

    {:ok, painting} =
      Rosary.update_painting_artwork(
        painting,
        %{
          "image_key" => "paintings/shared_test_painting/0123456789abcdef.jpg",
          "image_width" => 2000,
          "image_height" => 1500
        },
        actor: admin()
      )

    assert %{name: "shared_test_painting"} = PaintingLibrary.replaced("shared_test_painting")

    # Held from the first read: another process sees it without a read.
    assert Task.async(fn -> PaintingLibrary.replaced("shared_test_painting") end) |> Task.await()

    {:ok, _} = Rosary.update_painting(painting, %{image_license: nil}, actor: admin())
    assert PaintingLibrary.replaced("shared_test_painting")

    PaintingLibrary.reset()
    refute PaintingLibrary.replaced("shared_test_painting")
    assert PaintingLibrary.replacements() |> Map.has_key?("shared_test_painting") |> Kernel.not()
  end
end
