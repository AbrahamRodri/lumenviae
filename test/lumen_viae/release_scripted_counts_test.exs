defmodule LumenViae.ReleaseScriptedCountsTest do
  @moduledoc """
  `LumenViae.Release.scripted_counts/1`: lists what scripts left in the
  figures, and deletes it only when told to.
  """
  use LumenViae.DataCase, async: false

  import ExUnit.CaptureIO

  alias LumenViae.CentralTime
  alias LumenViae.Release
  alias LumenViae.Rosary
  alias LumenViae.Rosary.DevotionTally

  setup do
    record = fn source, ip ->
      {:ok, completion} =
        Rosary.record_completion(nil, %{form: "guided", source: source, ip: ip})

      completion.id
    end

    tally = fn surface ->
      Ash.Seed.seed!(DevotionTally, %{
        day: CentralTime.today(),
        event: "chant_played",
        surface: surface,
        count: 3
      })
    end

    tally.("ios")
    tally.("other")

    {:ok,
     script: record.("other", "198.51.100.7"),
     tested: record.("web", "203.0.113.9"),
     prayed: record.("ios", "192.0.2.4")}
  end

  defp run(opts), do: capture_io(fn -> assert Release.scripted_counts(opts) == :ok end)

  defp completions,
    do: 100 |> Rosary.get_recent_completions(actor: admin()) |> Enum.map(& &1.id)

  defp surfaces, do: DevotionTally |> Ash.read!(actor: admin()) |> Enum.map(& &1.surface)

  test "lists what neither app nor the website sent, and deletes nothing", context do
    output = run([])

    assert output =~ "completion #{context.script} "
    refute output =~ "completion #{context.tested} "
    refute output =~ "completion #{context.prayed} "
    assert output =~ "1 completion(s), 1 devotion row(s)"
    assert output =~ "Nothing deleted."

    assert length(completions()) == 3
    assert Enum.sort(surfaces()) == ["ios", "other"]
  end

  test "with delete: true takes exactly those, and a named network's", context do
    output = run(prefixes: ["203.0.113.0"], delete: true)

    assert output =~ "2 completion(s), 1 devotion row(s)"
    assert output =~ "Deleted."
    assert completions() == [context.prayed]
    assert surfaces() == ["ios"]
  end

  test "refuses an option it does not know" do
    assert_raise ArgumentError, fn -> Release.scripted_counts(dry_run: true) end
  end
end
