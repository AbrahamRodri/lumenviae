defmodule LumenViae.Rosary.RemovedArtworkTest do
  @moduledoc """
  Taking a painting down and putting it back: the record loses its key and
  measurements and keeps its credit, the removal keeps what was cleared,
  and a restore puts back exactly that. Only an admin may do either, or
  see what was taken down.
  """
  use LumenViae.DataCase, async: true

  alias LumenViae.Rosary

  defp set_with_painting do
    {:ok, set} =
      Rosary.create_meditation_set(
        %{name: "Removal #{System.unique_integer([:positive])}", category: "sorrowful"},
        actor: admin()
      )

    {:ok, set} =
      Rosary.update_meditation_set_artwork(
        set,
        %{
          "image_key" => "sets/#{set.id}/8f21c4d9e0b3a7f6.jpg",
          "image_width" => 1600,
          "image_height" => 2400,
          "image_variant_widths" => [480, 960],
          "image_alt" => "Christ falls beneath the cross.",
          "image_license" => "public_domain",
          "image_artist" => "Raphael"
        },
        actor: admin()
      )

    set
  end

  test "removing clears the painting and keeps its credit, and restoring puts it back" do
    set = set_with_painting()

    assert Enum.any?(
             Rosary.paintings_in_use(actor: admin()),
             &(&1.kind == "meditation_set" and &1.id == set.id)
           )

    {:ok, removed} = Rosary.remove_artwork("meditation_set", set.id, actor: admin())

    assert removed.label == set.name
    assert removed.image_key == set.image_key
    assert removed.image_variant_widths == [480, 960]
    assert removed.removed_by == to_string(admin().email)

    taken_down = Rosary.get_meditation_set!(set.id, actor: admin())
    assert taken_down.image_key == nil
    assert taken_down.image_width == nil
    assert taken_down.image_variant_widths == []
    assert taken_down.image_artist == "Raphael"

    refute Enum.any?(
             Rosary.paintings_in_use(actor: admin()),
             &(&1.kind == "meditation_set" and &1.id == set.id)
           )

    assert Enum.map(Rosary.list_removed_artwork!(actor: admin()), & &1.id)
           |> Enum.member?(removed.id)

    assert :ok = Rosary.restore_artwork(removed, actor: admin())

    restored = Rosary.get_meditation_set!(set.id, actor: admin())
    assert restored.image_key == set.image_key
    assert restored.image_width == 1600
    assert restored.image_height == 2400
    assert restored.image_variant_widths == [480, 960]
    refute Enum.any?(Rosary.list_removed_artwork!(actor: admin()), &(&1.id == removed.id))
  end

  test "a record with no painting has nothing to remove" do
    {:ok, set} =
      Rosary.create_meditation_set(%{name: "No painting", category: "joyful"}, actor: admin())

    assert {:error, _} = Rosary.remove_artwork("meditation_set", set.id, actor: admin())
    assert Rosary.list_removed_artwork!(actor: admin()) |> Enum.all?(&(&1.record_id != set.id))
  end

  test "only an admin may remove a painting or see what was removed" do
    set = set_with_painting()

    assert {:error, %Ash.Error.Forbidden{}} = Rosary.remove_artwork("meditation_set", set.id)
    assert Rosary.get_meditation_set!(set.id, actor: admin()).image_key == set.image_key

    {:ok, _removed} = Rosary.remove_artwork("meditation_set", set.id, actor: admin())
    assert_raise Ash.Error.Forbidden, fn -> Rosary.list_removed_artwork!() end
  end
end
