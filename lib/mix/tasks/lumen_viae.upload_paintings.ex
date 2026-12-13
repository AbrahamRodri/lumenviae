defmodule Mix.Tasks.LumenViae.UploadPaintings do
  @shortdoc "Uploads the iOS app's paintings to the public assets bucket"

  @moduledoc """
  Puts every painting listed in `priv/library/paintings.json`, and its
  smaller WebP copies, in the public assets bucket
  (`LumenViae.Curation.PaintingSeed`).

      mix lumen_viae.upload_paintings --source ../ios/app/Assets.xcassets --dry-run
      mix lumen_viae.upload_paintings --source ../ios/app/Assets.xcassets

  **Dry-run first.** The dry run checks that every file is the one listed
  and lists what a run would store; it asks the bucket nothing. Files
  already stored are not uploaded again, so a run is safe to repeat.

  This only stores files. Nothing is served until
  `LumenViae.Release.seed_paintings/1` adds the rows on the server.

  A real run needs AWS credentials that may write the public assets
  bucket, such as the scoped `lumenviae-agent` profile's:

      eval "$(aws configure export-credentials --profile lumenviae-agent --format env)"
  """

  use Mix.Task

  alias LumenViae.Curation.PaintingSeed

  @impl Mix.Task
  def run(args) do
    {opts, argv, invalid} =
      OptionParser.parse(args, strict: [source: :string, dry_run: :boolean])

    cond do
      invalid != [] -> Mix.raise("Invalid options: #{inspect(invalid)}")
      argv != [] -> Mix.raise("Unexpected arguments: #{inspect(argv)}")
      is_nil(opts[:source]) -> Mix.raise("--source is required: the app's Assets.xcassets")
      true -> upload(opts)
    end
  end

  defp upload(opts) do
    for app <- [:req, :ex_aws, :vix], do: {:ok, _} = Application.ensure_all_started(app)
    Mix.Task.run("app.config")

    case PaintingSeed.upload(opts[:source], dry_run: opts[:dry_run]) do
      {:ok, results} ->
        report(results, opts[:dry_run])

      {:error, problems} ->
        Mix.raise("Nothing was uploaded.\n" <> Enum.join(problems, "\n"))
    end
  end

  defp report(results, dry_run) do
    verb = if dry_run, do: "would be uploaded", else: "uploaded"
    for {:ok, line} <- results, do: Mix.shell().info("#{verb}: #{line}")

    %{ok: ok, skipped: skipped, failures: failures} = PaintingSeed.summarize(results)
    Mix.shell().info("\n#{ok} #{verb}, #{skipped} already in the bucket")

    if failures != [], do: Mix.raise(Enum.join(failures, "\n"))
  end
end
