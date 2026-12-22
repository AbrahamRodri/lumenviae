defmodule LumenViae.Repo.Migrations.TimeNarrationsUnderOneRule do
  @moduledoc """
  Replaces the line timings of the meditations' narrations with ones cut
  under one rule, the same pieces for both voices
  (`scripts/timed_pieces.py`), each piece timed in its own recording
  (`scripts/piece_timings.py`): `priv/narration_lines/pieces_frederick.json`
  and `pieces_female.json`, made by `scripts/retime.py meditations` from
  the live recordings on 21 Dec 2026.

  Data only: each update names the meditation, the voice and the exact S3
  key the timings were measured on, so a row that has since been recorded
  again is not touched, and a recording the script could not time keeps the
  lines it had. Running it twice writes the same values. `down` puts back
  the earlier timings from the files the earlier migrations loaded.
  """
  use Ecto.Migration

  @files [{"frederick", "pieces_frederick.json"}, {"female", "pieces_female.json"}]

  @earlier [
    {"female", "female.json"},
    {"frederick", "frederick_meditative.json"},
    {"female", "female_meditative.json"},
    {"frederick", "frederick_december.json"},
    {"female", "female_december.json"}
  ]

  def up, do: store(@files)

  def down, do: store(@earlier)

  # Unlogged: each statement carries a whole meditation's text.
  defp store(files) do
    for {voice, file} <- files,
        {id, %{"audio_file" => audio_file, "lines" => lines}} <- read(file) do
      repo().query!(
        "UPDATE meditation_narrations SET lines = $1 WHERE meditation_id = $2 AND voice = $3 AND s3_key = $4",
        [lines, String.to_integer(id), voice, "voices/#{voice}/" <> audio_file],
        log: false
      )
    end
  end

  defp read(file) do
    :lumen_viae
    |> Application.app_dir("priv/narration_lines/" <> file)
    |> File.read!()
    |> Jason.decode!()
  end
end
