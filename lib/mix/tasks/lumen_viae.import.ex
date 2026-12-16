defmodule Mix.Tasks.LumenViae.Import do
  @shortdoc "Imports meditations (and meditation sets) from a CSV file"

  @moduledoc """
  Imports meditations from a CSV file using the same engine as the admin
  upload UI (`LumenViae.Curation.CsvImport`), so imports can be run from
  the command line or driven by Claude Code.

      mix lumen_viae.import priv/repo/emmerich_joyful_mysteries.csv

  ## Options

    * `--dry-run` - validate the file (mystery names, changesets, label
      vocabulary) without writing to the database or enqueueing any
      recording
    * `--skip-audio` - import rows but ignore audio_filename columns
    * `--voice SLUG` - record only this voice (repeatable); every configured
      voice by default, see `LumenViae.Rosary.Voices`
    * `--concurrency N` - recordings at once on this machine while the task
      waits (default 3)

  ## Recording

  The rows are written first, and each row's narration is enqueued as one
  job per voice (`LumenViae.Curation.Jobs.NarrateMeditation`). This task's
  own node runs those jobs, so it stays until the last one has finished,
  printing each recording as it lands. Interrupt it and the jobs wait in
  the database's queue; the next run of anything that starts the app (this
  task, or `./dev.sh`) picks them up, and none of them pays ElevenLabs
  twice.

  ## Environment

  Recording requires ELEVEN_LABS_API_KEY plus AWS credentials for the S3 upload, as configured in runtime.exs.
  The task imports into the local database (`DEV_DATABASE` picks a copy;
  `config/dev.exs` does not read `DATABASE_URL`). For production, copy the file
  into the app container and import it on the Droplet,
  in a shell set up as docs/PROD_ACCESS.md, "Opening the shell", says:

      docker compose cp file.csv app:/tmp/file.csv
      docker compose exec app /app/bin/lumen_viae eval 'LumenViae.Release.import_csv("/tmp/file.csv")'

  See docs/CSV_IMPORT_GUIDE.md for the CSV format.
  """

  use Mix.Task

  alias LumenViae.Curation.AudioJobs

  @requirements ["app.start"]

  @impl Mix.Task
  def run(args) do
    {opts, argv, invalid} =
      OptionParser.parse(args,
        strict: [dry_run: :boolean, skip_audio: :boolean, voice: :keep, concurrency: :integer]
      )

    cond do
      invalid != [] ->
        Mix.raise("Invalid options: #{inspect(invalid)}")

      argv == [] ->
        Mix.raise(
          "Usage: mix lumen_viae.import PATH [--dry-run] [--skip-audio] [--voice SLUG]..."
        )

      true ->
        [path | _] = argv
        run_import(path, opts)
    end
  end

  defp run_import(path, opts) do
    batch = AudioJobs.new_batch()
    AudioJobs.subscribe(batch)

    import_opts = [
      batch: batch,
      dry_run: opts[:dry_run],
      skip_audio: opts[:skip_audio],
      voices: Keyword.get_values(opts, :voice),
      # An operator's shell already holds the database credentials, and
      # there is no signed-in admin to act as.
      authorize?: false
    ]

    results = LumenViae.Curation.CsvImport.import_file(path, import_opts)

    grouped = Enum.group_by(results, fn {status, _} -> status end)
    successes = Map.get(grouped, :ok, [])
    warnings = Map.get(grouped, :warning, [])
    errors = Map.get(grouped, :error, [])

    Enum.each(successes, fn {:ok, message} -> Mix.shell().info("OK    #{message}") end)
    Enum.each(warnings, fn {:warning, message} -> Mix.shell().info("WARN  #{message}") end)
    Enum.each(errors, fn {:error, message} -> Mix.shell().error("ERROR #{message}") end)

    Mix.shell().info(
      "\n#{length(successes)} succeeded, #{length(warnings)} with warnings, #{length(errors)} failed"
    )

    recordings =
      if opts[:dry_run], do: %{failed: 0}, else: AudioJobs.wait_here(batch, opts[:concurrency])

    if errors != [] or recordings.failed > 0, do: exit({:shutdown, 1})
  end
end
