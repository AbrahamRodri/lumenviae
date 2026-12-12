defmodule LumenViaeWeb.JsonApi.CountDevotionTest do
  @moduledoc """
  `POST /api/v2/events`: an app says a devotion was used, and today's count
  of it goes up by one. Nothing else about the request is kept.
  """
  use LumenViaeWeb.ConnCase, async: false

  import LumenViaeWeb.JsonApiHelpers

  alias LumenViae.CentralTime
  alias LumenViae.Rosary
  alias LumenViae.Rosary.DevotionEvents
  alias LumenViae.Rosary.DevotionTally
  alias LumenViae.Test.Addresses

  @ios "app/7 CFNetwork/3826.500.111 Darwin/25.0.0"
  @android "LumenViae-Android/1.0.0 (Android 14; Pixel 8)"

  setup do
    {:ok, conn: as(from_a_new_address(build_conn()), @ios)}
  end

  defp from_a_new_address(conn),
    do: put_req_header(conn, "fly-client-ip", Addresses.unique_ip())

  defp as(conn, agent), do: put_req_header(conn, "user-agent", agent)

  defp count(conn, attributes),
    do: post_v2(conn, "/events", %{data: %{type: "event", attributes: attributes}})

  defp tallies, do: Ash.read!(DevotionTally, actor: admin())

  test "every event in the vocabulary is counted, and answered with itself alone", %{conn: conn} do
    for event <- DevotionEvents.slugs() do
      body = conn |> count(%{event: event}) |> v2_response(201)
      assert %{"type" => "event", "attributes" => attributes} = body["data"]
      assert attributes == %{"event" => event}
    end

    assert tallies() |> Enum.map(& &1.event) |> Enum.sort() == Enum.sort(DevotionEvents.slugs())
  end

  test "a day, an event, a surface and a version share one row that goes up", %{conn: conn} do
    for _ <- 1..3, do: conn |> count(%{event: "chant_played"}) |> v2_response(201)

    for _ <- 1..2 do
      conn |> count(%{event: "chant_played", app_version: "3.2"}) |> v2_response(201)
    end

    conn |> as(@android) |> count(%{event: "chant_played"}) |> v2_response(201)
    conn |> as("SomeClient/1.0") |> count(%{event: "chant_played"}) |> v2_response(201)

    assert tallies() |> Enum.map(&{&1.surface, &1.app_version, &1.count}) |> Enum.sort() == [
             {"android", "", 1},
             {"ios", "", 3},
             {"ios", "3.2", 2},
             {"other", "", 1}
           ]

    today = CentralTime.today()
    assert Enum.all?(tallies(), &(&1.day == today))

    # The console reads it summed over the versions.
    assert Rosary.count_devotions_by_event!(7, actor: admin()) == [
             %{date: today, event: "chant_played", surface: "android", count: 1},
             %{date: today, event: "chant_played", surface: "ios", count: 5},
             %{date: today, event: "chant_played", surface: "other", count: 1}
           ]
  end

  test "nothing but the count can be kept: the row has no column for it" do
    columns = DevotionTally |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)
    assert Enum.sort(columns) == [:app_version, :count, :day, :event, :id, :surface]
  end

  test "an app version that is not a version is dropped, and the devotion counted", %{conn: conn} do
    conn
    |> count(%{event: "chant_played", app_version: "3.1-5F2B7C1E"})
    |> v2_response(201)

    assert [%{app_version: "", count: 1}] = tallies()
  end

  test "made-up versions stop adding rows, and are still counted", %{conn: conn} do
    for n <- 1..42, do: count(conn, %{event: "chant_played", app_version: "9.#{n}"})
    # One already seen keeps its own row.
    count(conn, %{event: "chant_played", app_version: "9.1"})

    counts = Map.new(tallies(), &{&1.app_version, &1.count})
    assert map_size(counts) == 41
    assert %{"" => 2, "9.1" => 2, "9.40" => 1} = counts
  end

  test "an unknown event is refused with a 422, whatever its length", %{conn: conn} do
    for event <- ["rosary_prayed", String.duplicate("x", 5_000)] do
      body = conn |> count(%{event: event}) |> v2_response(422)

      assert [
               %{
                 "status" => "422",
                 "code" => "unknown_event",
                 "source" => %{"pointer" => "/data/attributes/event"}
               }
             ] = body["errors"]
    end

    assert tallies() == []
  end

  test "a missing event, and a field the API does not take, are a 400", %{conn: conn} do
    for attributes <- [
          %{},
          %{event: ""},
          %{event: "chant_played", surface: "web"},
          %{event: "chant_played", device_id: "5F2B"},
          %{event: "chant_played", count: 500},
          %{event: "chant_played", day: "2020-01-01"}
        ] do
      conn |> count(attributes) |> v2_response(400)
    end

    assert tallies() == []
  end

  test "a crawler is refused", %{conn: conn} do
    body = conn |> as("curl/8.7.1") |> count(%{event: "chant_played"}) |> v2_response(403)

    assert [
             %{
               "code" => "automated_client",
               "detail" => "Automated clients cannot record devotions"
             }
           ] = body["errors"]

    assert tallies() == []
  end

  test "the public cannot read the counts" do
    assert {:error, %Ash.Error.Forbidden{}} = Ash.read(DevotionTally)

    assert_raise Ash.Error.Forbidden, fn -> Rosary.count_devotions_by_event!(7) end
  end

  describe "the limit" do
    setup do
      LumenViae.Test.HourWindow.clear_of_the_edge()

      LumenViae.Test.EnvStub.put_env([
        {:lumen_viae, :devotion_events_per_hour, 2},
        {:lumen_viae, :completions_per_hour, 1}
      ])
    end

    test "refuses an address over its own budget, saying how long to wait", %{conn: conn} do
      # An unknown event costs nothing.
      for _ <- 1..3, do: conn |> count(%{event: "nothing"}) |> v2_response(422)
      for _ <- 1..2, do: conn |> count(%{event: "chant_played"}) |> v2_response(201)

      refused = count(conn, %{event: "chant_played"})

      assert [%{"code" => "rate_limited", "detail" => "Too many devotions from this address"}] =
               refused |> v2_response(429) |> Map.fetch!("errors")

      assert [seconds] = get_resp_header(refused, "retry-after")
      assert String.to_integer(seconds) in 1..3600

      assert [%{count: 2}] = tallies()

      # Another address is untouched, and so is this one's Rosary.
      conn |> from_a_new_address() |> count(%{event: "chant_played"}) |> v2_response(201)

      conn
      |> post_v2("/completions", %{data: %{type: "completion", attributes: %{form: "guided"}}})
      |> v2_response(201)
    end
  end
end
