defmodule LumenViaeWeb.McpToolsTest do
  @moduledoc """
  The MCP server's tools, called over HTTP as Claude calls them: each does
  what the console does, as the admin who connected.

  Nothing here records: the jobs are enqueued and never run
  (`testing: :manual`).
  """
  use LumenViaeWeb.ConnCase, async: false

  alias LumenViae.Curation.AudioJobs
  alias LumenViae.Rosary
  alias LumenViae.Test.Mcp

  setup do
    admin = admin_fixture()
    %{"access_token" => token} = Mcp.connect(admin)
    %{admin: admin, token: token}
  end

  defp unique, do: System.unique_integer([:positive])

  defp mystery do
    {:ok, mystery} =
      Rosary.create_mystery(
        %{name: "Mystery #{unique()}", category: "joyful", order: 100 + unique()},
        actor: admin()
      )

    mystery
  end

  defp meditation(attrs \\ %{}) do
    {:ok, meditation} =
      Rosary.create_meditation(
        Map.merge(
          %{title: "Title #{unique()}", content: "A meditation.", mystery_id: mystery().id},
          attrs
        ),
        actor: admin()
      )

    meditation
  end

  defp set(meditations \\ []) do
    {:ok, set} =
      Rosary.create_meditation_set(%{name: "Set #{unique()}", category: "joyful"}, actor: admin())

    {:ok, _} =
      Rosary.arrange_meditation_set(set.id, Enum.map(meditations, & &1.id), actor: admin())

    set
  end

  defp order(set),
    do: set.id |> Rosary.list_meditations_in_set(actor: admin()) |> Enum.map(& &1.id)

  describe "the list" do
    @expected ~w(
      add_meditation_to_set archive_meditations arrange_book_prayer arrange_set assign_painting
      check_import completions_summary create_author create_book_order create_book_prayer
      create_meditation create_mystery create_novena create_set import_meditations list_authors
      list_book_orders list_book_prayers list_book_topics list_library_paintings
      list_marian_songs list_meditations list_mysteries list_novenas list_paintings
      list_paintings_to_replace list_removed_artwork list_sets mark_painting_to_replace
      needs_attention read_book_prayer read_history
      read_meditation read_novena read_set record_meditation recording_progress relabel_sets
      remove_artwork restore_artwork restore_version reword_novena_part spoken_rosary_coverage
      unarchive_meditations unassign_painting unmark_painting_to_replace update_author update_book_order
      update_book_prayer update_book_topic update_marian_song update_meditation update_mystery
      update_novena update_painting update_set
    )

    test "names every tool, each described", %{token: token} do
      %{"result" => %{"tools" => tools}} =
        token |> Mcp.request("tools/list") |> json_response(200)

      assert tools |> Enum.map(& &1["name"]) |> Enum.sort() == @expected
      for tool <- tools, do: assert(String.length(tool["description"]) > 20, tool["name"])
    end

    test "offers no storage pointer for a meditation", %{token: token} do
      %{"result" => %{"tools" => tools}} =
        token |> Mcp.request("tools/list") |> json_response(200)

      for name <- ~w(create_meditation update_meditation) do
        tool = Enum.find(tools, &(&1["name"] == name))

        assert tool["inputSchema"]["properties"]["input"]["properties"]
               |> Map.keys()
               |> Enum.sort() ==
                 ~w(author content mystery_id source title)
      end
    end
  end

  describe "meditations" do
    test "one is written, changed and read back, under the admin's name", context do
      %{token: token, admin: admin} = context

      assert {:ok, %{"id" => id}} =
               Mcp.call_tool(token, "create_meditation", %{
                 input: %{title: "First", content: "The words.", mystery_id: mystery().id}
               })

      assert {:ok, _} =
               Mcp.call_tool(token, "update_meditation", %{id: id, input: %{title: "Second"}})

      assert {:ok, %{"title" => "Second", "content" => "The words.", "archived?" => false}} =
               Mcp.call_tool(token, "read_meditation", %{id: id})

      assert {:ok, [edited, written]} =
               Mcp.call_tool(token, "read_history", %{
                 input: %{kind: "meditation", record_id: id}
               })

      assert edited["by"] == to_string(admin.email)
      refute Map.has_key?(edited["snapshot"], "narration_filename")
      assert edited["snapshot"]["title"] == "Second"

      assert {:ok, %{"title" => "First"}} =
               Mcp.call_tool(token, "restore_version", %{
                 input: %{kind: "meditation", record_id: id, version_id: to_string(written["id"])}
               })
    end

    test "a search finds by title and leaves the text out", %{token: token} do
      wanted = meditation(%{title: "Wanted #{unique()}"})
      meditation()

      assert {:ok, [found]} =
               Mcp.call_tool(token, "list_meditations", %{
                 filter: %{field: "title", operator: "contains", value: wanted.title}
               })

      assert found["id"] == wanted.id
      refute Map.has_key?(found, "content")
    end

    test "a mistake comes back as words, and writes nothing", %{token: token} do
      assert {:error, message} =
               Mcp.call_tool(token, "create_meditation", %{
                 input: %{content: "Words <break time=\"1s\"/> here", mystery_id: mystery().id}
               })

      assert message =~ "content"
      refute message =~ "unexpected error"
    end

    test "archiving several says which sets it hides, and can be undone", %{token: token} do
      [one, two] = [meditation(), meditation()]
      set = set([one])

      assert {:ok, %{"sets_now_hidden" => [%{"id" => hidden}]}} =
               Mcp.call_tool(token, "archive_meditations", %{
                 input: %{meditation_ids: [one.id, two.id]}
               })

      assert hidden == set.id
      assert Rosary.get_meditation!(two.id, actor: admin()).archived_at

      assert {:ok, %{"sets_now_visible" => [%{"id" => ^hidden}]}} =
               Mcp.call_tool(token, "unarchive_meditations", %{
                 input: %{meditation_ids: [one.id, two.id]}
               })
    end

    test "one unknown id archives none of them", %{token: token} do
      meditation = meditation()

      assert {:error, _} =
               Mcp.call_tool(token, "archive_meditations", %{
                 input: %{meditation_ids: [meditation.id, 999_999_999]}
               })

      refute Rosary.get_meditation!(meditation.id, actor: admin()).archived_at
    end
  end

  describe "sets" do
    test "a set is created, filled, and reads in prayer order", %{token: token} do
      [one, two, three] = for _ <- 1..3, do: meditation()

      assert {:ok, %{"id" => id}} =
               Mcp.call_tool(token, "create_set", %{
                 input: %{name: "From Claude #{unique()}", category: "joyful", labels: ["Saints"]}
               })

      assert {:ok, _} =
               Mcp.call_tool(token, "add_meditation_to_set", %{
                 input: %{meditation_set_id: id, meditation_id: one.id, order: 1}
               })

      # Adds two, moves one, all at once.
      assert {:ok, %{"visible" => true}} =
               Mcp.call_tool(token, "arrange_set", %{
                 input: %{set_id: id, meditation_ids: [three.id, one.id, two.id]}
               })

      assert {:ok, %{"set_memberships" => memberships}} =
               Mcp.call_tool(token, "read_set", %{id: id})

      assert Enum.map(memberships, & &1["meditation"]["id"]) == [three.id, one.id, two.id]
    end

    test "a bad arrangement leaves the set as it was", %{token: token} do
      [one, two] = [meditation(), meditation()]
      set = set([one, two])

      for ids <- [[two.id, two.id], [two.id, 999_999_999]] do
        assert {:error, _} =
                 Mcp.call_tool(token, "arrange_set", %{
                   input: %{set_id: set.id, meditation_ids: ids}
                 })
      end

      assert order(set) == [one.id, two.id]
    end

    test "several are relabelled at once, or none", %{token: token} do
      sets = [set(), set()]
      ids = Enum.map(sets, & &1.id)

      assert {:ok, [%{"labels" => ["Saints", "Scriptural"]}, _]} =
               Mcp.call_tool(token, "relabel_sets", %{
                 input: %{set_ids: ids, labels: ["Saints", "Scriptural"]}
               })

      assert {:error, message} =
               Mcp.call_tool(token, "relabel_sets", %{
                 input: %{set_ids: ids, labels: ["Not a label"]}
               })

      assert message =~ "labels"

      for id <- ids do
        assert Rosary.get_meditation_set!(id, actor: admin()).labels == ["Saints", "Scriptural"]
      end
    end
  end

  describe "importing and recording" do
    defp csv(mystery_name, extra \\ "") do
      "mystery_name,content,title,audio_filename\n" <>
        "#{mystery_name},The words.,Imported #{unique()},clip-#{unique()}.mp3\n" <> extra
    end

    test "a CSV with any error is refused whole", %{token: token} do
      before = Rosary.count_meditations(actor: admin())
      csv = csv(mystery().name, "No Such Mystery,Words.,,\n")

      assert {:ok, %{"can_import" => false, "error_count" => 1}} =
               Mcp.call_tool(token, "check_import", %{input: %{csv: csv}})

      assert {:error, message} =
               Mcp.call_tool(token, "import_meditations", %{input: %{csv: csv}})

      assert message =~ "nothing was imported"
      assert message =~ "row 2"
      assert Rosary.count_meditations(actor: admin()) == before
    end

    test "a row that fails while importing undoes the rows before it", %{token: token} do
      before = Rosary.count_meditations(actor: admin())
      name = mystery().name
      set = "Imported set #{unique()}"

      # Both pass the check: one title is too long to store, and one place
      # in the set is taken twice.
      too_long = csv(name, "#{name},Words.,#{String.duplicate("a", 300)},\n")

      taken_place = """
      mystery_name,content,title,set_name,set_category,order
      #{name},The words.,One,#{set},joyful,1
      #{name},The words.,Two,#{set},joyful,1
      """

      for csv <- [too_long, taken_place], record <- [false, true] do
        assert {:error, message} =
                 Mcp.call_tool(token, "import_meditations", %{input: %{csv: csv, record: record}})

        assert message =~ "nothing was imported"
        assert message =~ "row 2"
      end

      assert Rosary.count_meditations(actor: admin()) == before
      refute Rosary.get_meditation_set_by_name(set, nil, actor: admin())
      assert AudioJobs.in_flight() == []
    end

    test "a clean CSV imports its text and records nothing unasked", %{token: token} do
      before = Rosary.count_meditations(actor: admin())

      assert {:ok, %{"done" => [_row], "recording" => false}} =
               Mcp.call_tool(token, "import_meditations", %{input: %{csv: csv(mystery().name)}})

      assert Rosary.count_meditations(actor: admin()) == before + 1
      assert AudioJobs.in_flight() == []
    end

    test "recording answers what it would do until the cost is confirmed", %{token: token} do
      meditation = meditation(%{narration_filename: "clip-#{unique()}.mp3"})
      input = %{meditation_id: meditation.id, voice: Rosary.default_voice().slug}

      assert {:ok, %{"recording" => false, "done" => [_would_record]}} =
               Mcp.call_tool(token, "record_meditation", %{input: input})

      assert AudioJobs.in_flight() == []

      assert {:ok, %{"recording" => true, "batch" => batch}} =
               Mcp.call_tool(token, "record_meditation", %{
                 input: Map.put(input, :confirm_cost, true)
               })

      assert {:ok, %{"pending" => 1, "failures" => []}} =
               Mcp.call_tool(token, "recording_progress", %{input: %{batch: batch}})
    end

    # The job itself skips a recording that already speaks the text, so one
    # on record must not keep an edited meditation from being recorded.
    test "a meditation already on record can be recorded again", %{token: token} do
      file = "clip-#{unique()}.mp3"
      voice = Rosary.default_voice().slug
      meditation = meditation(%{narration_filename: file})

      {:ok, _} =
        Rosary.record_narration(meditation, voice, "voices/#{voice}/#{file}", actor: admin())

      assert {:ok, %{"batch" => batch}} =
               Mcp.call_tool(token, "record_meditation", %{
                 input: %{meditation_id: meditation.id, voice: voice, confirm_cost: true}
               })

      assert {:ok, %{"pending" => 1}} =
               Mcp.call_tool(token, "recording_progress", %{input: %{batch: batch}})
    end
  end

  describe "reports" do
    test "the working list is the dashboard's", %{token: token} do
      set = set()

      assert {:ok, rows} = Mcp.call_tool(token, "needs_attention")
      empty = Enum.find(rows, &(&1["label"] == "Sets with no meditations yet"))
      assert set.name in empty["names"]
    end

    test "completions are counted", %{token: token} do
      set = set([meditation()])
      {:ok, _} = Rosary.record_completion(set.id, %{source: "web"})

      assert {:ok, %{"headline" => %{"today" => 1}, "by_set" => [%{"set_name" => name}]}} =
               Mcp.call_tool(token, "completions_summary", %{input: %{days: 7}})

      assert name == set.name
    end

    test "every other read answers", %{token: token} do
      for tool <-
            ~w(list_authors list_mysteries list_sets list_paintings list_paintings_to_replace list_removed_artwork spoken_rosary_coverage) do
        assert {:ok, list} = Mcp.call_tool(token, tool)
        assert is_list(list), tool
      end
    end
  end

  describe "paintings" do
    test "one is marked to replace, taken down and put back", %{token: token} do
      {:ok, author} = Rosary.create_author(%{name: "Author #{unique()}"}, actor: admin())

      {:ok, author} =
        Rosary.update_author_artwork(
          author,
          %{
            image_key: "authors/#{unique()}.jpg",
            image_width: 800,
            image_height: 600,
            image_updated_at: DateTime.utc_now()
          },
          actor: admin()
        )

      assert {:ok, [%{"record_id" => id, "kind" => "author"}]} =
               Mcp.call_tool(token, "list_paintings")

      assert id == author.id

      assert {:ok, _} =
               Mcp.call_tool(token, "mark_painting_to_replace", %{
                 input: %{kind: "author", record_id: id}
               })

      assert {:ok, [%{"record_id" => ^id, "mark_id" => mark}]} =
               Mcp.call_tool(token, "list_paintings_to_replace")

      assert {:ok, [%{"to_replace" => true}]} = Mcp.call_tool(token, "list_paintings")
      assert {:ok, _} = Mcp.call_tool(token, "unmark_painting_to_replace", %{id: mark})
      assert {:ok, []} = Mcp.call_tool(token, "list_paintings_to_replace")

      assert {:ok, _} =
               Mcp.call_tool(token, "remove_artwork", %{
                 input: %{kind: "author", record_id: id}
               })

      assert {:ok, [%{"id" => removed}]} = Mcp.call_tool(token, "list_removed_artwork")
      assert {:ok, []} = Mcp.call_tool(token, "list_paintings")
      assert {:ok, _} = Mcp.call_tool(token, "restore_artwork", %{id: removed})
      assert {:ok, [_back]} = Mcp.call_tool(token, "list_paintings")
    end

    test "one of the apps' paintings is described, shown with a prayer and taken off it", %{
      token: token
    } do
      {:ok, painting} = Rosary.create_painting(%{name: "mcp_#{unique()}"}, actor: admin())

      assert {:ok, %{}} =
               Mcp.call_tool(token, "update_painting", %{
                 id: painting.id,
                 input: %{image_alt: "A saint.", image_license: "cc0"}
               })

      assert Rosary.get_painting!(painting.id, actor: admin()).image_alt == "A saint."

      assert {:ok, %{"id" => assignment}} =
               Mcp.call_tool(token, "assign_painting", %{
                 input: %{subject: "prayer:memorare", painting_name: painting.name}
               })

      assert {:ok, [%{"assignments" => [%{"subject" => "prayer:memorare"}]}]} =
               Mcp.call_tool(token, "list_library_paintings")

      assert {:ok, [_assigned]} =
               Mcp.call_tool(token, "read_history", %{
                 input: %{kind: "painting_assignment", record_id: assignment}
               })

      assert {:ok, _} = Mcp.call_tool(token, "unassign_painting", %{id: assignment})
      assert Rosary.list_painting_assignments!(actor: admin()) == []
    end
  end

  test "nobody but an admin may run the console's actions" do
    for resource <- Ash.Domain.Info.resources(LumenViae.Console),
        action <- Ash.Resource.Info.actions(resource) do
      refute Ash.can?({resource, action.name}, nil), "#{inspect(resource)} #{action.name}"
    end
  end

  describe "the Prayer Book" do
    setup do
      {:ok, _counts} = Rosary.open_prayer_book(actor: admin())
      :ok
    end

    defp first(token, tool, key) do
      assert {:ok, [found]} =
               Mcp.call_tool(token, tool, %{
                 filter: %{field: "key", operator: "eq", value: key}
               })

      found
    end

    test "a prayer is found, read whole, changed and put back", %{token: token} do
      found = first(token, "list_book_prayers", "memorare")
      refute Map.has_key?(found, "english")

      assert {:ok, %{"english" => "Remember" <> _, "note" => note}} =
               Mcp.call_tool(token, "read_book_prayer", %{id: found["id"]})

      assert {:ok, _} =
               Mcp.call_tool(token, "update_book_prayer", %{
                 id: found["id"],
                 input: %{note: "Said in need."}
               })

      assert {:ok, [_edit, first]} =
               Mcp.call_tool(token, "read_history", %{
                 input: %{kind: "book_prayer", record_id: found["id"]}
               })

      assert {:ok, %{"note" => ^note}} =
               Mcp.call_tool(token, "restore_version", %{
                 input: %{
                   kind: "book_prayer",
                   record_id: found["id"],
                   version_id: first["id"]
                 }
               })
    end

    test "a prayer is added to a topic, and a mistake comes back as words", %{token: token} do
      assert {:ok, _} =
               Mcp.call_tool(token, "create_book_prayer", %{
                 input: %{key: "test_prayer", title: "A Test", english: "Lord, hear us."}
               })

      topic = first(token, "list_book_topics", "needs")

      assert {:ok, %{"sections" => [%{"prayer_ids" => prayers} | _]}} =
               Mcp.call_tool(token, "arrange_book_prayer", %{
                 id: topic["id"],
                 input: %{prayer_id: "test_prayer", section: hd(topic["sections"])["title"]}
               })

      assert List.last(prayers) == "test_prayer"

      assert {:error, message} =
               Mcp.call_tool(token, "arrange_book_prayer", %{
                 id: topic["id"],
                 input: %{prayer_id: "no_such", section: hd(topic["sections"])["title"]}
               })

      assert message =~ "no_such"
    end

    test "a novena is added whole, then reworded with its prayer", %{token: token} do
      assert {:ok, _} =
               Mcp.call_tool(token, "create_book_prayer", %{
                 input: %{key: "test_novena", title: "A Novena", english: "Pray for us."}
               })

      topic = first(token, "list_book_topics", "saints")

      assert {:ok, _} =
               Mcp.call_tool(token, "arrange_book_prayer", %{
                 id: topic["id"],
                 input: %{prayer_id: "test_novena", section: hd(topic["sections"])["title"]}
               })

      part = %{kind: "prayer", id: "test_novena_p", title: "Prayer", text: "Pray for us."}

      assert {:ok, %{"id" => id}} =
               Mcp.call_tool(token, "create_novena", %{
                 input: %{
                   key: "test",
                   title: "A Novena",
                   detail: "Nine days.",
                   prayer_id: "test_novena",
                   chapter_id: "saints",
                   days: for(n <- 1..9, do: %{number: n, title: "Day #{n}", parts: [part]})
                 }
               })

      assert {:ok, _} =
               Mcp.call_tool(token, "reword_novena_part", %{
                 id: id,
                 input: %{part_id: "test_novena_p", text: "Pray for us all."}
               })

      assert {:ok, %{"days" => days}} = Mcp.call_tool(token, "read_novena", %{id: id})
      assert length(days) == 9

      for %{"parts" => [%{"text" => text, "title" => title}]} <- days,
          do: assert({text, title} == {"Pray for us all.", "Prayer"})

      twin = first(token, "list_book_prayers", "test_novena")

      assert {:ok, %{"english" => "Pray for us all."}} =
               Mcp.call_tool(token, "read_book_prayer", %{id: twin["id"]})
    end
  end
end
