defmodule LumenViaeWeb.TogetherChannelTest do
  # Not async: the limit on opening Rosaries is one counter for the machine
  use ExUnit.Case, async: false

  import Phoenix.ChannelTest

  alias LumenViae.Together
  alias LumenViaeWeb.TogetherSocket

  @endpoint LumenViaeWeb.Endpoint

  @rosary %{
    "category" => "joyful",
    "form" => "scriptural",
    "voice" => "adam",
    "rate" => 1.1,
    "extras" => ["st_michael"]
  }

  setup do
    key = 32 |> :crypto.strong_rand_bytes() |> Base.url_encode64()
    %{key: key, topic: "together:" <> Together.code(key)}
  end

  defp connected do
    {:ok, socket} = connect(TogetherSocket, %{})
    socket
  end

  defp lead(topic, key, more \\ %{}) do
    subscribe_and_join(connected(), topic, Map.merge(%{"key" => key, "rosary" => @rosary}, more))
  end

  defp follow(topic), do: subscribe_and_join(connected(), topic, %{})

  defp place(more \\ %{}) do
    Map.merge(
      %{
        "step" => 12,
        "mystery" => 0,
        "bead" => 3,
        "kind" => "prayer:hail_mary",
        "at" => 2.5,
        "playing" => true
      },
      more
    )
  end

  defp leave_quietly(socket) do
    Process.unlink(socket.channel_pid)
    ref = leave(socket)
    assert_reply ref, :ok
  end

  test "a guest waits, begins with the host and follows", %{key: key, topic: topic} do
    {:ok, view, host} = lead(topic, key)
    assert %{place: nil, people: 0, host: true, now: now} = view
    assert is_integer(now)

    {:ok, view, _guest} = follow(topic)

    assert view.rosary == %{
             category: "joyful",
             form: "scriptural",
             voice: "adam",
             rate: 1.1,
             extras: ["st_michael"]
           }

    assert %{place: nil, people: 1, host: true} = view
    assert_push "people", %{count: 1}

    now = Together.now()
    ref = push(host, "place", place(%{"as_of" => now - 40}))
    assert_reply ref, :ok
    as_of = now - 40

    assert_push "place", %{
      step: 12,
      kind: "prayer:hail_mary",
      at: 2.5,
      playing: true,
      finished: false,
      as_of: ^as_of
    }

    # One who comes late is told where the Rosary stands
    {:ok, view, _late} = follow(topic)
    assert %{place: %{step: 12}, people: 2} = view

    ref = push(host, "rosary", %{@rosary | "voice" => "sarah"})
    assert_reply ref, :ok
    assert_push "rosary", %{voice: "sarah"}
  end

  test "only the key leads", %{key: key, topic: topic} do
    assert {:error, %{reason: :refused}} = lead(topic, String.duplicate("x", 43))
    assert {:error, %{reason: :refused}} = lead(topic, "short")
    assert {:error, %{reason: :refused}} = lead(topic, 12)
    assert {:error, %{reason: :ended}} = follow(topic)

    {:ok, _, _host} = lead(topic, key)
    {:ok, _, guest} = follow(topic)

    for {event, payload} <- [{"place", place()}, {"rosary", @rosary}, {"end", %{}}] do
      ref = push(guest, event, payload)
      assert_reply ref, :error, %{reason: :refused}
    end
  end

  test "what a host sends is checked", %{key: key, topic: topic} do
    for wrong <- [
          %{"category" => "cheerful"},
          %{"form" => "<script>"},
          %{"voice" => "a b"},
          %{"rate" => 9},
          %{"extras" => "all"}
        ] do
      assert {:error, %{reason: :invalid}} =
               lead(topic, key, %{"rosary" => Map.merge(@rosary, wrong)})
    end

    {:ok, _, host} = lead(topic, key)

    for wrong <- [
          %{"step" => -1},
          %{"step" => "12"},
          %{"mystery" => 7},
          %{"kind" => "<b>"},
          %{"at" => nil},
          %{"playing" => 1}
        ] do
      ref = push(host, "place", place(wrong))
      assert_reply ref, :error, %{reason: :invalid}
    end

    # Not begun is where a Rosary starts, never where it goes back to
    ref = push(host, "place", nil)
    assert_reply ref, :error, %{reason: :invalid}

    # A clock far from ours is not believed
    {:ok, _, _guest} = follow(topic)
    before = Together.now()
    ref = push(host, "place", place(%{"as_of" => 5, "name" => "dropped"}))
    assert_reply ref, :ok
    assert_push "place", told
    assert told.as_of >= before
    refute Map.has_key?(told, "name")

    ref = push(host, "sing", %{})
    assert_reply ref, :error, %{reason: :invalid}
  end

  test "a host who drops out comes back to the lead", %{key: key, topic: topic} do
    {:ok, _, host} = lead(topic, key)
    {:ok, _, _guest} = follow(topic)
    ref = push(host, "place", place())
    assert_reply ref, :ok

    leave_quietly(host)
    assert_push "host", %{here: false}

    # Back without saying where it stands: the place is kept
    {:ok, view, again} = lead(topic, key)
    assert %{place: %{step: 12}, people: 1} = view
    assert_push "host", %{here: true}

    ref = push(again, "end", %{})
    assert_reply ref, :ok
    assert_push "ended", %{}
    assert {:error, %{reason: :ended}} = follow(topic)
  end

  test "the older of a host's two connections no longer leads", %{key: key, topic: topic} do
    {:ok, _, older} = lead(topic, key)
    {:ok, _, newer} = lead(topic, key)
    ref = push(older, "place", place())
    assert_reply ref, :error, %{reason: :refused}

    # Its going is not the host's
    {:ok, _, _guest} = follow(topic)
    leave_quietly(older)
    ref = push(newer, "place", place())
    assert_reply ref, :ok
    refute_push "host", %{here: false}
  end

  test "a key that takes the lead over and over is stopped", %{key: key} do
    code = Together.code(key)
    answers = for _ <- 1..245, do: Together.lead(code, key, @rosary, nil)
    assert {:ok, _, _} = hd(answers)
    assert {:error, :busy} in answers
  end

  test "a phone is told when the Rosary's process fails", %{key: key, topic: topic} do
    {:ok, _, host} = lead(topic, key)
    Process.unlink(host.channel_pid)
    Process.exit(host.assigns.room, :kill)
    assert_push "lost", %{}
  end

  test "a message Phoenix cannot read is taken as a heartbeat, unlogged", %{topic: topic} do
    alias LumenViaeWeb.TogetherSerializer, as: Serializer
    text = &Serializer.decode!(&1, opcode: :text)

    assert %{topic: ^topic, event: "phx_join", payload: %{"key" => "k"}} =
             text.(Jason.encode!(["1", "1", topic, "phx_join", %{key: "k"}]))

    # Phoenix takes a number for a ref, so this does too
    assert %{ref: 1, event: "phx_join"} =
             text.(Jason.encode!([nil, 1, topic, "phx_join", %{}]))

    for wrong <- [
          "{",
          ~s({"key": "secret"}),
          Jason.encode!(["1", "1", "rosary:1", "phx_join", %{}]),
          Jason.encode!(["1", "1", topic, "phx_join", "secret"]),
          Jason.encode!([%{}, "1", topic, "phx_join", %{}])
        ] do
      assert %{topic: "phoenix", event: "heartbeat"} = text.(wrong)
    end

    assert %{event: "heartbeat"} = Serializer.decode!(<<0, 1>>, opcode: :binary)
  end

  test "guests are counted as they come and go, up to twenty", %{key: key, topic: topic} do
    {:ok, _, _host} = lead(topic, key)
    guests = for _ <- 1..20, do: follow(topic) |> elem(2)
    assert_push "people", %{count: 20}
    assert {:error, %{reason: :full}} = follow(topic)

    # The counts on the way up include a nineteen of their own
    for n <- 1..19, do: assert_received(%Phoenix.Socket.Message{payload: %{count: ^n}})

    leave_quietly(hd(guests))
    assert_push "people", %{count: 19}
    assert {:ok, _, _} = follow(topic)
  end

  test "the clock is answered, and a flood is not", %{key: key, topic: topic} do
    {:ok, _, host} = lead(topic, key)
    ref = push(host, "clock", %{})
    assert_reply ref, :ok, %{now: now}
    assert abs(now - Together.now()) < 5_000

    # Two windows' worth, so one is passed wherever the first ends
    for _ <- 1..85, do: push(host, "clock", %{})
    assert_receive %Phoenix.Socket.Reply{status: :error, payload: %{reason: :too_many}}
  end

  test "one address opens so many Rosaries and no more" do
    ip = "203.0.113.77"

    # Twice the budget and a little more, so the clock's window turning
    # while this runs cannot let them all through
    answers =
      for _ <- 1..65 do
        key = 32 |> :crypto.strong_rand_bytes() |> Base.url_encode64()
        Together.lead(Together.code(key), key, @rosary, nil, ip)
      end

    assert {:ok, _, _} = hd(answers)
    assert {:error, :busy} in answers
  end

  test "the limit is on the address the connection came from", %{key: key, topic: topic} do
    info = %{
      peer_data: %{address: {198, 51, 100, 9}, port: 1, ssl_cert: nil},
      x_headers: [{"x-real-ip", "203.0.113.78"}]
    }

    {:ok, socket} = connect(TogetherSocket, %{}, connect_info: info)
    assert socket.assigns.ip == "203.0.113.78"
    {:ok, plain} = connect(TogetherSocket, %{}, connect_info: %{info | x_headers: []})
    assert plain.assigns.ip == "198.51.100.9"

    for _ <- 1..65 do
      key = 32 |> :crypto.strong_rand_bytes() |> Base.url_encode64()
      Together.lead(Together.code(key), key, @rosary, nil, "203.0.113.78")
    end

    assert {:error, %{reason: :busy}} =
             subscribe_and_join(socket, topic, %{"key" => key, "rosary" => @rosary})
  end

  describe "a Rosary left behind" do
    alias LumenViae.Together.Room

    test "ends when the host has been away too long" do
      {:ok, room} = start_supervised({Room, host_away_ms: 20})
      host = spawn(fn -> Process.sleep(:infinity) end)
      {:ok, _, _} = GenServer.call(room, {:lead, host, %{}, nil})
      {:ok, _, _} = GenServer.call(room, {:follow, self()})
      Process.exit(host, :kill)
      assert_receive {:together, "host", %{here: false}}
      assert_receive {:together, "ended", _}
    end

    test "and when nobody came to lead it" do
      {:ok, room} = start_supervised({Room, host_away_ms: 20})
      ref = Process.monitor(room)
      assert_receive {:DOWN, ^ref, :process, ^room, :normal}
    end

    test "and after its longest, whoever is there" do
      {:ok, room} = start_supervised({Room, longest_ms: 50})
      {:ok, _, _} = GenServer.call(room, {:lead, self(), %{}, nil})
      assert_receive {:together, "ended", _}
    end
  end
end
