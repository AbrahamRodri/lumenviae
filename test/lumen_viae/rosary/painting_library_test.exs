defmodule LumenViae.Rosary.PaintingLibraryTest do
  @moduledoc """
  The apps' paintings: named once, assigned to one subject at a time,
  served only when published, each change kept and reversible, and written
  by an admin alone.
  """
  use LumenViaeWeb.ConnCase, async: true

  import LumenViae.DataCase, only: [errors_on: 1]
  import LumenViaeWeb.JsonApiHelpers

  alias LumenViae.Rosary
  alias LumenViae.Rosary.PaintingSubjects

  @picture %{
    "image_key" => "paintings/a/8f21c4d9e0b3a7f6.jpg",
    "image_width" => 1200,
    "image_height" => 1600,
    "image_variant_widths" => [480, 960]
  }
  @credit %{image_alt: "A woman at prayer.", image_license: "public_domain", image_artist: "Reni"}

  defp name, do: "test_#{System.unique_integer([:positive])}"

  defp painting(credit \\ @credit) do
    {:ok, painting} = Rosary.create_painting(Map.put(credit, :name, name()), actor: admin())
    {:ok, painting} = Rosary.update_painting_artwork(painting, @picture, actor: admin())
    painting
  end

  defp show(subject, painting, attrs \\ %{}) do
    Rosary.assign_painting(
      Map.merge(%{subject: subject, painting_name: painting.name}, attrs),
      actor: admin()
    )
  end

  defp document(sections \\ "version,updated_at,paintings,assignments") do
    build_conn()
    |> get_v2("/paintings?fields[painting_library]=#{sections}")
    |> v2_response(200)
    |> get_in(["data", "attributes"])
  end

  describe "a painting" do
    test "is named in lowercase words, once" do
      for bad <- ["Has Space", "UPPER", "1st", "dash-ed"] do
        assert {:error, error} = Rosary.create_painting(%{name: bad}, actor: admin())
        assert %{name: [_]} = errors_on(error)
      end

      painting = painting()
      assert {:error, _} = Rosary.create_painting(%{name: painting.name}, actor: admin())
    end

    test "keeps its name whatever is edited" do
      assert {:error, _} = Rosary.update_painting(painting(), %{name: "other"}, actor: admin())
    end

    test "is restored to an earlier credit from its history" do
      painting = painting()
      {:ok, edited} = Rosary.update_painting(painting, %{image_artist: "Wrong"}, actor: admin())

      [_edit, before | _] = Rosary.list_history(edited, actor: admin())
      {:ok, restored} = Rosary.restore_version(edited, before.id, actor: admin())

      assert restored.image_artist == "Reni"
      assert restored.image_key == @picture["image_key"]
    end

    test "cannot be deleted while something is shown with it" do
      painting = painting()
      {:ok, assignment} = show("topic:mass", painting)
      assert {:error, _} = Rosary.delete_painting(painting, actor: admin())

      {:ok, _} = Rosary.unassign_painting(assignment, actor: admin())
      assert {:ok, _} = Rosary.delete_painting(painting, actor: admin())
    end
  end

  describe "an assignment" do
    test "replaces the one the subject had, framing and caption included" do
      {first, second} = {painting(), painting()}

      {:ok, _} = show("prayer:memorare", first, %{focal_x: 0.2, focal_y: 0.3, caption: "One"})
      {:ok, replaced} = show("prayer:memorare", second)

      assert [only] =
               Enum.filter(
                 Rosary.list_painting_assignments!(actor: admin()),
                 &(&1.subject == "prayer:memorare")
               )

      assert only.id == replaced.id
      assert only.painting_name == second.name
      assert {only.focal_x, only.focal_y, only.caption} == {nil, nil, nil}

      # And what it was is in its history, to put back.
      [_now, before] = Rosary.list_history(only, actor: admin())
      {:ok, restored} = Rosary.restore_version(only, before.id, actor: admin())
      assert restored.painting_name == first.name
      assert restored.caption == "One"
    end

    test "is refused for a subject no app has, or a painting there is not" do
      for bad <- ["prayer:nothing", "nonsense", "topic:", "saint:jude"] do
        assert {:error, error} = show(bad, painting())
        assert %{subject: [message]} = errors_on(error)
        assert message =~ "not something the apps show"
      end

      assert {:error, _} = show("topic:mass", %{name: "not_there"})
    end

    test "has both halves of a focal point, in range, or neither" do
      painting = painting()
      assert {:error, _} = show("topic:mass", painting, %{focal_x: 0.5})
      assert {:error, _} = show("topic:mass", painting, %{focal_x: 0.5, focal_y: 1.2})
      assert {:ok, _} = show("topic:mass", painting, %{focal_x: 0.5, focal_y: 1.0})
    end
  end

  test "every kind of subject is listed, and each is known" do
    subjects = PaintingSubjects.all()

    for kind <- PaintingSubjects.kinds() do
      assert Enum.any?(subjects, fn {subject, _} -> String.starts_with?(subject, kind <> ":") end),
             kind
    end

    for {subject, label} <- subjects do
      assert PaintingSubjects.known?(subject)
      assert is_binary(label) and label != "", subject
    end

    assert PaintingSubjects.known?("mystery:seven_sorrows_7")
    refute PaintingSubjects.known?("mystery:joyful_6")
    assert PaintingSubjects.label("gone:thing") == "gone:thing"
  end

  describe "GET /api/v2/paintings" do
    test "answers the bare request with the version and the date alone", %{conn: conn} do
      body = conn |> get_v2("/paintings") |> v2_response(200)

      assert %{"type" => "painting_library", "id" => "current", "attributes" => attributes} =
               body["data"]

      assert attributes |> Map.keys() |> Enum.sort() == ["updated_at", "version"]
    end

    test "serves a published painting, and what is shown with it" do
      painting = painting()
      {:ok, _} = show("hour:laudes", painting, %{focal_x: 0.5, focal_y: 0.2, caption: "Dawn"})

      document = document()
      assert [served] = document["paintings"]
      assert served["name"] == painting.name
      assert served["artwork"]["url"] =~ @picture["image_key"]
      assert served["artwork"]["width"] == 1200
      assert served["artwork"]["attribution"]["artist"] == "Reni"
      assert Enum.map(served["artwork"]["variants"], & &1["width"]) == [480, 960]

      assert document["assignments"] == [
               %{
                 "subject" => "hour:laudes",
                 "painting" => painting.name,
                 "focal_x" => 0.5,
                 "focal_y" => 0.2,
                 "caption" => "Dawn"
               }
             ]
    end

    test "leaves out a painting with no licence, and its assignments" do
      painting = painting(%{image_alt: "No licence"})
      {:ok, _} = show("hour:laudes", painting)

      assert %{"paintings" => [], "assignments" => []} = document()
    end

    test "moves its version for what is served, and only that" do
      empty = document()["version"]
      painting = painting()
      served = document()["version"]
      assert served != empty

      {:ok, assignment} = show("hour:laudes", painting)
      assigned = document()["version"]
      assert assigned != served

      painting(%{})
      assert document()["version"] == assigned

      {:ok, _} = Rosary.unassign_painting(assignment, actor: admin())
      assert document()["version"] == served

      {:ok, removed} = Rosary.remove_artwork("painting", painting.id, actor: admin())
      assert document()["version"] == empty

      :ok = Rosary.restore_artwork(removed, actor: admin())
      assert document()["version"] == served
    end
  end

  test "only an admin writes, and anyone may read" do
    painting = painting()
    {:ok, assignment} = show("topic:mass", painting)

    assert {:error, %Ash.Error.Forbidden{}} = Rosary.create_painting(%{name: name()})
    assert {:error, %Ash.Error.Forbidden{}} = Rosary.update_painting(painting, %{image_alt: "x"})
    assert {:error, %Ash.Error.Forbidden{}} = Rosary.update_painting_artwork(painting, @picture)
    assert {:error, %Ash.Error.Forbidden{}} = Rosary.delete_painting(painting)
    assert {:error, %Ash.Error.Forbidden{}} = Rosary.unassign_painting(assignment)

    assert {:error, %Ash.Error.Forbidden{}} =
             Rosary.assign_painting(%{subject: "topic:mass", painting_name: painting.name})

    assert [_] = Rosary.list_library_paintings!()
    assert [_] = Rosary.list_painting_assignments!()
    assert Rosary.list_history(painting) == []
  end
end
