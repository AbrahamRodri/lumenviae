defmodule LumenViae.Rosary.PageViewTallyTest do
  @moduledoc """
  The page view counts: what is kept of where a visitor came from, the
  buffer that holds the counts until they are written, and the report.
  """
  use LumenViae.DataCase, async: true

  alias LumenViae.CentralTime
  alias LumenViae.Rosary
  alias LumenViae.Rosary.PageViewTally
  alias LumenViae.Rosary.PageViewTally.Buffer
  alias LumenViae.Rosary.PageViewTally.Origin

  # A buffer of the test's own, flushed by hand in the test's process, so
  # the write is inside its sandbox.
  defp buffer(opts \\ []) do
    start_supervised!({Buffer, Keyword.merge([name: nil, interval: nil], opts)})
  end

  defp view(attrs \\ %{}) do
    Map.merge(
      %{
        day: CentralTime.today(),
        path: "/mysteries/:category",
        referrer_host: "",
        utm_source: "",
        utm_medium: "",
        utm_campaign: ""
      },
      attrs
    )
  end

  defp count(buffer, view, times), do: for(_ <- 1..times, do: Buffer.count(view, buffer))

  defp tallies, do: Ash.read!(PageViewTally, actor: admin())

  describe "the origin" do
    @own ["www.lumenviae.org", "localhost"]

    defp host(referrer), do: Origin.new(referrer, %{}, @own).referrer_host

    test "keeps the referring site's host and nothing else of the address" do
      assert host("https://www.Reddit.com/r/Catholicism/comments/abc?user=42#top") == "reddit.com"
      assert host("android-app://com.google.android.gm/") == "com.google.android.gm"
    end

    test "is nobody for this site's own pages, under either name" do
      assert host("https://www.lumenviae.org/mysteries") == ""
      assert host("https://lumenviae.org/") == ""
    end

    test "is nobody for what is not a site" do
      for referrer <- [
            nil,
            "",
            "not a url",
            "http://",
            "https://localhost:4000/",
            "http://203.0.113.7:8080/x",
            "http://[2001:db8::1]/",
            "https://exa mple.com/",
            "https://<script>.com/",
            "https://" <> String.duplicate("a", 200) <> ".com/"
          ] do
        assert host(referrer) == "", inspect(referrer)
      end
    end

    test "keeps a campaign's tags, one spelling of each" do
      assert %{utm_source: "parish newsletter", utm_medium: "email", utm_campaign: "advent-2026"} =
               Origin.new(
                 nil,
                 %{
                   "utm_source" => " Parish Newsletter ",
                   "utm_medium" => "Email",
                   "utm_campaign" => "advent-2026"
                 },
                 @own
               )
    end

    test "drops a tag that could be about somebody, or is not a tag" do
      for tag <- [
            "6f9619ff-8b86-d011-b42d-00c04fc964ff",
            "d41d8cd98f00b204e9800998ecf8427e",
            "120210987654321000",
            "jane@example.com",
            String.duplicate("x", 65),
            ["a"],
            %{"a" => "b"},
            "<b>",
            ""
          ] do
        assert Origin.new(nil, %{"utm_campaign" => tag}, @own).utm_campaign == "", inspect(tag)
      end
    end
  end

  describe "the buffer" do
    test "writes each page and origin once, with its count" do
      buffer = buffer()
      count(buffer, view(), 3)
      count(buffer, view(%{referrer_host: "reddit.com"}), 2)

      assert tallies() == []
      assert Buffer.flush(buffer) == 5

      assert tallies() |> Enum.map(&{&1.referrer_host, &1.count}) |> Enum.sort() == [
               {"", 3},
               {"reddit.com", 2}
             ]
    end

    test "adds to what the day already has, each row its own amount" do
      buffer = buffer()
      count(buffer, view(), 3)
      count(buffer, view(%{path: "/"}), 1)
      Buffer.flush(buffer)

      count(buffer, view(), 10)
      count(buffer, view(%{path: "/"}), 4)
      Buffer.flush(buffer)

      assert tallies() |> Enum.map(&{&1.path, &1.count}) |> Enum.sort() == [
               {"/", 5},
               {"/mysteries/:category", 13}
             ]
    end

    test "keeps what it could not write, and counts it once when it can" do
      buffer = buffer()
      # A path longer than its column: the whole write is refused.
      Buffer.count(view(%{path: String.duplicate("x", 300)}), buffer)
      count(buffer, view(), 2)

      assert {:error, _reason} = Buffer.flush(buffer)
      assert tallies() == []
      assert %{counts: held} = :sys.get_state(buffer)
      assert held[view()] == 2

      # With the row that was refused gone, the next write goes through.
      :sys.replace_state(buffer, &%{&1 | counts: Map.take(&1.counts, [view()])})
      assert Buffer.flush(buffer) == 2
      assert [%{count: 2}] = tallies()
      assert Buffer.flush(buffer) == 0
    end

    test "writes by itself every interval, and once more when it is stopped" do
      buffer = buffer(interval: 20)
      Ecto.Adapters.SQL.Sandbox.allow(LumenViae.Repo, self(), buffer)
      Buffer.count(view(), buffer)
      assert eventually(fn -> match?([%{count: 1}], tallies()) end)
      stop_supervised!(Buffer)

      buffer = buffer(interval: :timer.minutes(5))
      Ecto.Adapters.SQL.Sandbox.allow(LumenViae.Repo, self(), buffer)
      count(buffer, view(), 3)
      stop_supervised!(Buffer)
      assert [%{count: 4}] = tallies()
    end

    defp eventually(check, tries \\ 100) do
      check.() ||
        (tries > 0 && Process.sleep(10) == :ok && eventually(check, tries - 1))
    end

    test "past the day's ceiling of origins, counts the page and not the origin" do
      buffer = buffer(most_origins_a_day: 2)

      for n <- 1..4, do: Buffer.count(view(%{utm_campaign: "made up #{n}"}), buffer)
      # One already seen keeps its name.
      Buffer.count(view(%{utm_campaign: "made up 1"}), buffer)
      Buffer.flush(buffer)

      assert tallies() |> Enum.map(&{&1.referrer_host, &1.utm_campaign, &1.count}) |> Enum.sort() ==
               [{"", "made up 1", 2}, {"", "made up 2", 1}, {"(other)", "", 2}]

      # The next day starts again.
      tomorrow = Date.add(CentralTime.today(), 1)
      Buffer.count(view(%{day: tomorrow, utm_campaign: "new day"}), buffer)
      Buffer.flush(buffer)
      assert Enum.any?(tallies(), &(&1.day == tomorrow and &1.utm_campaign == "new day"))
    end
  end

  describe "the report" do
    test "counts by day, page, referrer and campaign, over the period" do
      today = CentralTime.today()
      buffer = buffer()
      count(buffer, view(%{path: "/"}), 5)
      count(buffer, view(%{referrer_host: "reddit.com"}), 2)

      count(
        buffer,
        view(%{utm_source: "parish", utm_medium: "email", utm_campaign: "advent"}),
        3
      )

      count(buffer, view(%{path: "/", day: Date.add(today, -6)}), 1)
      count(buffer, view(%{path: "/", day: Date.add(today, -7)}), 7)
      Buffer.flush(buffer)

      report = Rosary.page_view_report!(7, actor: admin())
      assert report.total == 11
      assert report.by_day == %{today => 10, Date.add(today, -6) => 1}

      assert report.pages == [
               %{path: "/", count: 6},
               %{path: "/mysteries/:category", count: 5}
             ]

      assert report.referrers == [%{host: "reddit.com", count: 2}]

      assert report.campaigns == [
               %{source: "parish", medium: "email", campaign: "advent", count: 3}
             ]

      assert Rosary.page_view_report!(nil, actor: admin()).total == 18
    end

    test "is the console's alone" do
      assert_raise Ash.Error.Forbidden, fn -> Rosary.page_view_report!(7) end
      refute Ash.can?({PageViewTally, :add_views}, nil)
      assert {:error, %Ash.Error.Forbidden{}} = Ash.read(PageViewTally)
    end
  end
end
