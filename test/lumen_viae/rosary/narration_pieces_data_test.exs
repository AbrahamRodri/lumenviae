defmodule LumenViae.Rosary.NarrationPiecesDataTest do
  @moduledoc """
  The meditations' line timings cut under one rule
  (`priv/narration_lines/pieces_<voice>.json`, made by `scripts/retime.py`):
  both voices cut a meditation into the same pieces, and each voice's
  pieces can be followed: in order, none ending before it starts or after
  the next begins, spoken words only.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../priv/narration_lines", __DIR__)
  @voices ["frederick", "female"]

  setup_all do
    %{
      timings:
        Map.new(@voices, fn voice ->
          {voice, Path.join(@root, "pieces_#{voice}.json") |> File.read!() |> Jason.decode!()}
        end)
    }
  end

  test "both voices cut each meditation into the same pieces", %{timings: timings} do
    [first, second] = Enum.map(@voices, &Map.fetch!(timings, &1))
    shared = Enum.filter(Map.keys(first), &Map.has_key?(second, &1))
    assert length(shared) > 100

    for id <- shared do
      assert texts(first[id]) == texts(second[id]), "meditation #{id} is cut two ways"
    end
  end

  for voice <- @voices do
    test "#{voice}'s pieces run in order and never overlap", %{timings: timings} do
      for {id, %{"audio_file" => file, "lines" => lines}} <- timings[unquote(voice)] do
        assert String.ends_with?(file, ".mp3"), "#{id} names #{file}"
        assert lines != [], "#{id} has no pieces"

        Enum.reduce(lines, 0.0, fn %{"text" => text, "start" => start, "end" => stop}, previous ->
          assert is_binary(text) and text != "", "#{id} has an empty piece"
          refute text =~ "[", "#{id} has a direction tag in #{inspect(text)}"
          assert start >= previous and stop > start, "#{id}: #{inspect(text)} is out of order"
          stop
        end)
      end
    end
  end

  defp texts(%{"lines" => lines}), do: Enum.map(lines, & &1["text"])
end
