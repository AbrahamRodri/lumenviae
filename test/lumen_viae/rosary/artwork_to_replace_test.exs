defmodule LumenViae.Rosary.ArtworkToReplaceTest do
  @moduledoc """
  Marking a painting in use as one to find a better image for: the mark
  keeps the painting in use, lists it, lapses once a new painting is
  uploaded, and only an admin may make or see one.
  """
  use LumenViae.DataCase, async: true

  alias LumenViae.Rosary

  defp set_with_painting(key \\ "sets/0/1f2e3d4c5b6a7980.jpg") do
    {:ok, set} =
      Rosary.create_meditation_set(
        %{name: "Better #{System.unique_integer([:positive])}", category: "joyful"},
        actor: admin()
      )

    upload(set, key)
  end

  defp upload(set, key) do
    {:ok, set} =
      Rosary.update_meditation_set_artwork(
        set,
        %{
          "image_key" => key,
          "image_width" => 1200,
          "image_height" => 1500,
          "image_alt" => "The Nativity.",
          "image_license" => "public_domain"
        },
        actor: admin()
      )

    set
  end

  defp in_use(set),
    do:
      Enum.find(
        Rosary.paintings_in_use(actor: admin()),
        &(&1.kind == "meditation_set" and &1.id == set.id)
      )

  defp to_replace?(set),
    do: Enum.any?(Rosary.paintings_to_replace(actor: admin()), &(&1.id == set.id))

  test "a marked painting stays in use and is listed to replace" do
    set = set_with_painting()
    refute in_use(set).to_replace

    {:ok, mark} = Rosary.mark_artwork_to_replace("meditation_set", set.id, actor: admin())

    assert mark.label == set.name
    assert mark.image_key == set.image_key
    assert mark.marked_by == to_string(admin().email)
    assert in_use(set).to_replace.id == mark.id
    assert to_replace?(set)
    assert Rosary.get_meditation_set!(set.id, actor: admin()).image_key == set.image_key
  end

  test "marking twice keeps one mark" do
    set = set_with_painting()
    {:ok, first} = Rosary.mark_artwork_to_replace("meditation_set", set.id, actor: admin())
    {:ok, again} = Rosary.mark_artwork_to_replace("meditation_set", set.id, actor: admin())

    assert first.id == again.id
    assert Enum.count(Rosary.list_artwork_marks!(actor: admin()), &(&1.record_id == set.id)) == 1
  end

  test "a new painting clears the mark, and unmarking takes it off" do
    set = set_with_painting()
    {:ok, _mark} = Rosary.mark_artwork_to_replace("meditation_set", set.id, actor: admin())

    replaced = upload(set, "sets/0/aa11bb22cc33dd44.jpg")
    refute in_use(replaced).to_replace
    refute to_replace?(replaced)

    {:ok, mark} = Rosary.mark_artwork_to_replace("meditation_set", set.id, actor: admin())
    assert mark.image_key == "sets/0/aa11bb22cc33dd44.jpg"
    assert to_replace?(replaced)

    :ok = Rosary.unmark_artwork_to_replace(mark, actor: admin())
    refute to_replace?(replaced)
  end

  test "a record with no painting, or an unknown kind, cannot be marked" do
    {:ok, set} =
      Rosary.create_meditation_set(%{name: "Bare #{System.unique_integer()}", category: "joyful"},
        actor: admin()
      )

    assert {:error, _} = Rosary.mark_artwork_to_replace("meditation_set", set.id, actor: admin())
    assert {:error, _} = Rosary.mark_artwork_to_replace("chalice", set.id, actor: admin())
  end

  test "the public may neither mark nor see the marks" do
    set = set_with_painting()

    assert {:error, %Ash.Error.Forbidden{}} =
             Rosary.mark_artwork_to_replace("meditation_set", set.id, actor: nil)

    assert_raise Ash.Error.Forbidden, fn -> Rosary.list_artwork_marks!(actor: nil) end
  end
end
