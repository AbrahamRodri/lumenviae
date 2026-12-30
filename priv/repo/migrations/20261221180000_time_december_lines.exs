defmodule LumenViae.Repo.Migrations.TimeDecemberLines do
  @moduledoc """
  Stores the line timings of the 16 recordings that had none on 21 Dec
  2026, 8 meditations in both voices (`priv/narration_scripts/december_recordings.csv`):
  the five of Advent & Christmas, recorded after the others were timed, and
  three the aligner had refused (Newman's for the Ascension, Faber's for the
  Visitation, Guéranger's for the Crowning with Thorns). Frederick's are in
  `priv/narration_lines/frederick_december.json` and Arabella's in
  `priv/narration_lines/female_december.json`, both made by
  `scripts/narration_lines.py --fetch` from the live recordings.

  Data only, and only those rows: each update names the meditation, the
  voice and the exact S3 key the timings were measured on, so a row that
  has since been recorded again keeps no stale timings and nothing else is
  touched. Running it twice writes the same values. `down` clears the
  lines of the same rows.
  """
  use Ecto.Migration

  @files [{"frederick", "frederick_december.json"}, {"female", "female_december.json"}]

  # Unlogged: each statement carries a whole meditation's text.
  def up do
    for {meditation_id, voice, s3_key, lines} <- timings() do
      repo().query!(
        "UPDATE meditation_narrations SET lines = $1 WHERE meditation_id = $2 AND voice = $3 AND s3_key = $4",
        [lines, meditation_id, voice, s3_key],
        log: false
      )
    end
  end

  def down do
    for {meditation_id, voice, s3_key, _lines} <- timings() do
      repo().query!(
        "UPDATE meditation_narrations SET lines = NULL WHERE meditation_id = $1 AND voice = $2 AND s3_key = $3",
        [meditation_id, voice, s3_key],
        log: false
      )
    end
  end

  defp timings do
    for {voice, file} <- @files,
        {id, %{"audio_file" => audio_file, "lines" => lines}} <- read(file) do
      {String.to_integer(id), voice, "voices/#{voice}/" <> audio_file, lines}
    end
  end

  defp read(file) do
    :lumen_viae
    |> Application.app_dir("priv/narration_lines/" <> file)
    |> File.read!()
    |> Jason.decode!()
  end
end
