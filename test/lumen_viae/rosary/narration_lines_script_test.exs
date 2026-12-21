defmodule LumenViae.Rosary.NarrationLinesScriptTest do
  @moduledoc """
  The aligner that times the recordings (`scripts/narration_lines.py`) is
  Python, run by hand on a Mac. Its own tests
  (`scripts/test_narration_lines.py`, standard library only) run here so a
  change to its rules is checked with everything else.
  """
  use ExUnit.Case, async: true

  @tests Path.expand("../../../scripts/test_narration_lines.py", __DIR__)

  test "the aligner's own tests pass" do
    python = System.find_executable("python3") || flunk("python3 is not installed")
    {output, status} = System.cmd(python, [@tests], stderr_to_stdout: true)
    assert status == 0, output
  end
end
