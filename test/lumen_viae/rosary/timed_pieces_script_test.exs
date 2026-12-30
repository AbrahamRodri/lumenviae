defmodule LumenViae.Rosary.TimedPiecesScriptTest do
  @moduledoc """
  The rule that cuts a spoken text into timed pieces, and the timing of a
  piece, are Python run by hand on a Mac (`scripts/timed_pieces.py`,
  `scripts/piece_timings.py`). Their own tests, standard library only, run
  here so a change to the rule is checked with everything else.
  """
  use ExUnit.Case, async: true

  @scripts Path.expand("../../../scripts", __DIR__)

  for file <- ["test_timed_pieces.py", "test_piece_timings.py"] do
    test "#{file} passes" do
      python = System.find_executable("python3") || flunk("python3 is not installed")

      {output, status} =
        System.cmd(python, [Path.join(@scripts, unquote(file))], stderr_to_stdout: true)

      assert status == 0, output
    end
  end
end
