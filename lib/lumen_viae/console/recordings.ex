defmodule LumenViae.Console.Recordings do
  @moduledoc """
  Importing meditations and recording them, as tools for an admin's Claude.
  No table; see `LumenViae.Console`.

  Two rules are kept here rather than left to the caller. An import runs
  only when the same CSV checks with no error, as `mix lumen_viae.import`
  asks, and writes every row or none. And nothing that costs money happens unasked: an import is text only
  unless `record` is true, and a recording answers what it would do until
  `confirm_cost` is true.
  """
  use Ash.Resource, domain: LumenViae.Console, authorizers: [Ash.Policy.Authorizer]

  alias Ash.Error.Changes.InvalidArgument
  alias LumenViae.Curation.{AudioJobs, AudioRegeneration, CsvImport, RosaryAudioGeneration}

  actions do
    action :check_import, :map do
      description "Checks a CSV without writing anything."

      argument :csv, :string do
        allow_nil? false
        description "The whole file, header row included."
      end

      run &__MODULE__.check/2
    end

    action :import_meditations, :map do
      description "Imports a CSV that checks with no error."

      argument :csv, :string do
        allow_nil? false
        description "The whole file, header row included."
      end

      argument :record, :boolean do
        allow_nil? false
        default false

        description "Also record every row that has an audio_filename, in every voice. Costs money."
      end

      run &__MODULE__.import/2
    end

    action :record_meditation, :map do
      description "Records a meditation in one voice."
      argument :meditation_id, :integer, allow_nil?: false

      argument :voice, :string do
        allow_nil? false
        description "The voice's slug, as spoken_rosary_coverage lists them."
      end

      argument :again, :boolean do
        allow_nil? false
        default false

        description "Pay for another take even where the voice's recording already speaks this text."
      end

      argument :confirm_cost, :boolean do
        allow_nil? false
        default false
        description "False answers what would be recorded. True records it, which costs money."
      end

      run &__MODULE__.record/2
    end

    action :recording_progress, :map do
      description "How far a batch of recordings has come."

      argument :batch, :string do
        allow_nil? false
        description "The batch import_meditations or record_meditation answered."
      end

      run &__MODULE__.progress/2
    end

    action :spoken_rosary_coverage, {:array, :map} do
      description "Which of the spoken Rosary's clips each voice has recorded."
      run &__MODULE__.coverage/2
    end
  end

  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end

    policy always() do
      forbid_if always()
    end
  end

  @doc false
  def check(%{arguments: %{csv: csv}}, %{actor: admin}) do
    with {:ok, preview} <- preview(csv, admin) do
      {:ok, Map.put(preview, :can_import, preview.error_count == 0 and preview.total > 0)}
    end
  end

  @doc false
  def import(%{arguments: %{csv: csv, record: record?}}, %{actor: admin}) do
    with {:ok, preview} <- preview(csv, admin),
         :ok <- without_errors(preview),
         batch = AudioJobs.new_batch(),
         {:ok, done} <- import_rows(csv, admin, batch, record?) do
      {:ok,
       %{
         done: done,
         warnings:
           for(row <- preview.rows, text <- row.warnings, do: "row #{row.index}: #{text}"),
         batch: record? && batch,
         recording: record?
       }}
    end
  end

  defp import_rows(csv, admin, batch, record?) do
    results =
      CsvImport.import_string(csv,
        actor: admin,
        batch: batch,
        skip_audio: not record?,
        keep_audio_filenames: true,
        all_or_nothing: true
      )

    case results do
      [{:error, message}] -> invalid("nothing was imported. #{message}")
      results -> {:ok, Enum.map(results, &elem(&1, 1))}
    end
  end

  @doc false
  def record(%{arguments: arguments}, %{actor: admin}) do
    %{meditation_id: id, voice: voice, again: again?, confirm_cost: confirmed?} = arguments
    batch = AudioJobs.new_batch()

    results =
      AudioRegeneration.run({:meditation, id},
        voices: [voice],
        force: again?,
        dry_run: not confirmed?,
        batch: batch,
        actor: admin
      )

    {:ok, Map.merge(report(results), %{batch: confirmed? && batch, recording: confirmed?})}
  end

  @doc false
  def progress(%{arguments: %{batch: batch}}, _context) do
    failures = for {label, reason} <- AudioJobs.failures(batch), do: %{of: label, reason: reason}
    {:ok, batch |> AudioJobs.progress() |> Map.put(:failures, failures)}
  end

  @doc false
  def coverage(_input, _context) do
    {:ok,
     for {voice, entries} <- RosaryAudioGeneration.cached_coverage() do
       %{
         voice: voice.slug,
         name: voice.name,
         total: length(entries),
         missing: for(%{status: :missing, key: key} <- entries, do: key),
         unchecked: Enum.count(entries, &(&1.status == :unknown))
       }
     end}
  end

  defp preview(csv, admin) do
    case CsvImport.preview_string(csv, actor: admin) do
      {:ok, preview} -> {:ok, preview}
      {:error, message} -> invalid(message)
    end
  end

  defp without_errors(%{total: 0}), do: invalid("has no rows")
  defp without_errors(%{error_count: 0}), do: :ok

  defp without_errors(%{rows: rows}) do
    rows
    |> Enum.reject(&(&1.errors == []))
    |> Enum.map_join("; ", &"row #{&1.index}: #{Enum.join(&1.errors, ", ")}")
    |> then(&invalid("nothing was imported. #{&1}"))
  end

  defp invalid(message), do: {:error, InvalidArgument.exception(field: :csv, message: message)}

  defp report(results) do
    messages = Enum.group_by(results, &elem(&1, 0), &elem(&1, 1))

    %{
      done: Map.get(messages, :ok, []),
      warnings: Map.get(messages, :warning, []),
      errors: Map.get(messages, :error, [])
    }
  end
end
