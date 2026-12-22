defmodule LumenViae.Release do
  @moduledoc """
  Used for executing DB release tasks when run in production without Mix
  installed.
  """

  require Logger

  @app :lumen_viae

  # The tasks here run from an operator's shell, which already holds the
  # database credentials, and there is no signed-in admin to act as, so
  # every domain call they make skips the policies.
  @operator [authorize?: false]

  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end

    # The Prayer Book's Spanish ships as a file; its new words need a date
    # later than any edit made in the console since they were written.
    {:ok, :ok, _} =
      Ecto.Migrator.with_repo(LumenViae.Repo, fn _repo ->
        LumenViae.Rosary.date_prayer_book_spanish(@operator)
      end)

    # Run seeds idempotently after migrations
    # This adds new meditations/mysteries without wiping existing data
    # System.put_env("FORCE_SEED", "true")
    # seed()
  end

  def rollback(repo, version) do
    load_app()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  def seed do
    load_app()

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn _repo ->
          # Run the seed script
          seed_script = Path.join([:code.priv_dir(@app), "repo", "seeds.exs"])

          if File.exists?(seed_script) do
            Code.eval_file(seed_script)
          end
        end)
    end
  end

  @doc """
  Imports meditations from a CSV file inside a production release, where Mix
  tasks are unavailable. Accepts the same options as
  `LumenViae.Curation.CsvImport.import_string/2`, plus `wait: false`.

      /app/bin/lumen_viae eval 'LumenViae.Release.import_csv("/tmp/file.csv")'

  The rows are written here; each narration is enqueued as a job, which the
  running app records on its `elevenlabs` queue. This task then waits for
  the recordings and prints them as they finish, unless `wait: false`
  (the jobs carry on either way; follow them at `/admin/jobs`). See
  "Recording jobs from a release task" below.
  """
  def import_csv(path, opts \\ []) do
    load_app()
    start_audio_clients()

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn _repo ->
          with_audio_jobs(opts, fn opts ->
            results =
              LumenViae.Curation.CsvImport.import_file(path, Keyword.merge(opts, @operator))

            print_results(results)
          end)
        end)
    end

    :ok
  end

  @doc """
  Replaces the text of existing meditations from a CSV inside a production
  release and re-records them. Accepts the options of
  `LumenViae.Curation.CsvUpdate.update_string/2`.

      /app/bin/lumen_viae eval 'LumenViae.Release.update_csv("/tmp/fixes.csv", dry_run: true)'
  """
  def update_csv(path, opts \\ []) do
    load_app()
    start_audio_clients()

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn _repo ->
          with_audio_jobs(opts, fn opts ->
            results =
              LumenViae.Curation.CsvUpdate.update_file(path, Keyword.merge(opts, @operator))

            print_results(results)
          end)
        end)
    end

    :ok
  end

  @doc """
  Regenerates ElevenLabs audio inside a production release, replacing the
  S3 objects so already-imported meditations pick up new pause logic, a new
  model, or a new voice without re-importing. Takes one of `set: "Set
  Name"`, `id: 42` or `all: true`, plus the options of
  `LumenViae.Curation.AudioRegeneration.run/2`: `voices: ["female"]`,
  `only_missing: true`, `force: true`, `dry_run: true`, and `wait: false`.
  The recordings are jobs the running app does; see "Recording jobs from
  a release task" below.

      /app/bin/lumen_viae eval 'LumenViae.Release.regenerate_audio(set: "Set Name", dry_run: true)'
      /app/bin/lumen_viae eval 'LumenViae.Release.regenerate_audio(all: true, voices: ["female"], only_missing: true)'
  """
  def regenerate_audio(opts) do
    load_app()
    start_audio_clients()

    target =
      case {opts[:set], opts[:id], opts[:all]} do
        {set_name, nil, nil} when is_binary(set_name) ->
          {:set, set_name}

        {nil, id, nil} when is_integer(id) ->
          {:meditation, id}

        {nil, nil, true} ->
          :all

        _ ->
          raise ArgumentError, "pass one of set: \"Set Name\", id: 42 or all: true"
      end

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn _repo ->
          with_audio_jobs(opts, fn opts ->
            LumenViae.Curation.AudioRegeneration.run(
              target,
              [
                voices: Keyword.get(opts, :voices),
                only_missing: Keyword.get(opts, :only_missing, false),
                force: Keyword.get(opts, :force, false),
                dry_run: Keyword.get(opts, :dry_run, false),
                batch: opts[:batch],
                progress: &print_progress/1
              ] ++ @operator
            )
          end)
        end)
    end

    :ok
  end

  @doc """
  Copies every original narration - the root-level object each
  meditation's `audio_url` used to name - to its place under the male voice
  prefix, `voices/male/<filename>`, where the narrations table now expects
  it. Server-side copies: nothing is downloaded, and the originals are left
  in place to be deleted by hand once the new layout has been verified.

  Idempotent: an object already at its destination is skipped, so the task
  can be re-run after a partial failure. Run it once, around the deploy
  that introduces voices (see docs/CSV_IMPORT_GUIDE.md):

      /app/bin/lumen_viae eval 'LumenViae.Release.copy_narration_to_voice_prefix()'
  """
  def copy_narration_to_voice_prefix do
    load_app()
    start_audio_clients()

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn _repo ->
          LumenViae.Curation.NarrationRelocation.run([progress: &print_progress/1] ++ @operator)
        end)
    end

    :ok
  end

  @doc """
  Makes the WebP display variants of every stored painting that is missing
  some, leaving the originals untouched (see
  `LumenViae.Curation.ArtworkVariants`). Takes `dry_run: true`, which reads
  the database and lists what would be made without downloading,
  uploading or writing anything. Idempotent, so a run cut short can be
  repeated. Always dry-run first:

      /app/bin/lumen_viae eval 'LumenViae.Release.artwork_variants(dry_run: true)'
      /app/bin/lumen_viae eval 'LumenViae.Release.artwork_variants()'

  Returns `LumenViae.Curation.ArtworkVariants.summarize/1`'s counts
  (`succeeded`, `warnings`, `failed`, `failures`), and logs each failure.
  """
  def artwork_variants(opts \\ []) do
    load_app()
    start_audio_clients()

    results =
      Enum.flat_map(repos(), fn repo ->
        {:ok, results, _} =
          Ecto.Migrator.with_repo(repo, fn _repo ->
            LumenViae.Curation.ArtworkVariants.run(
              [dry_run: Keyword.get(opts, :dry_run, false), progress: &print_progress/1] ++
                @operator
            )
          end)

        results
      end)

    summary = LumenViae.Curation.ArtworkVariants.summarize(results)
    for failure <- summary.failures, do: Logger.error("Artwork variants: #{failure}")
    summary
  end

  @doc """
  Adds the paintings the iOS app carries to the painting library, and what
  each is shown with (`LumenViae.Curation.PaintingSeed`). Run
  `mix lumen_viae.upload_paintings` first: a painting whose files are not
  in the bucket is refused. What the library already has is left alone, so
  a second run never undoes an edit. Always dry-run first:

      /app/bin/lumen_viae eval 'LumenViae.Release.seed_paintings(dry_run: true)'
      /app/bin/lumen_viae eval 'LumenViae.Release.seed_paintings()'

  Returns `PaintingSeed.summarize/1`'s counts, and logs each failure.
  """
  def seed_paintings(opts \\ []) do
    load_app()
    start_audio_clients()

    results =
      Enum.flat_map(repos(), fn repo ->
        {:ok, results, _} =
          Ecto.Migrator.with_repo(repo, fn _repo ->
            LumenViae.Curation.PaintingSeed.seed(
              [dry_run: Keyword.get(opts, :dry_run, false)] ++ @operator
            )
          end)

        results
      end)

    summary = LumenViae.Curation.PaintingSeed.summarize(results)
    for failure <- summary.failures, do: Logger.error("Painting library: #{failure}")
    summary
  end

  @doc """
  Brings the Prayer Book into the database, so that it is edited in the
  console (`LumenViae.Rosary.open_prayer_book/1`), as the button on the
  console's Prayer Book page does. Nothing served changes: the version and
  the date stay the file's. Once only.

      /app/bin/lumen_viae eval 'LumenViae.Release.open_prayer_book()'

  Returns `{:ok, counts}`, or `{:error, :already_open}`.
  """
  def open_prayer_book do
    load_app()

    {:ok, answer, _} =
      Ecto.Migrator.with_repo(LumenViae.Repo, fn _repo ->
        LumenViae.Rosary.open_prayer_book(@operator)
      end)

    answer
  end

  @doc """
  Writes "St." with its full stop in the Prayer Book's own words, once,
  for the book already in the database
  (`LumenViae.Curation.SaintFullStops`): titles, names, notes, origins,
  credits and details, never a prayer's own text. Each entry changes as an
  admin's edit does, so the book's version and date move and the apps
  fetch it again. Always dry-run first:

      /app/bin/lumen_viae eval 'LumenViae.Release.saint_full_stops(dry_run: true)'
      /app/bin/lumen_viae eval 'LumenViae.Release.saint_full_stops()'

  Prints every line with its old and new words, then the picture credits
  it cannot change, and returns the counts. A second run changes nothing.
  """
  def saint_full_stops(opts \\ []) do
    load_app()

    {:ok, {results, left}, _} =
      Ecto.Migrator.with_repo(LumenViae.Repo, fn _repo ->
        opts = [dry_run: Keyword.get(opts, :dry_run, false)] ++ @operator

        {LumenViae.Curation.SaintFullStops.run(opts),
         LumenViae.Curation.SaintFullStops.left(opts)}
      end)

    for %{entry: entry, lines: lines, result: result} <- results do
      IO.puts("#{entry}: #{full_stop_result(result)}")
      for {field, old, new} <- lines, do: IO.puts("  #{field}\n    - #{old}\n    + #{new}")
    end

    for {entry, credit} <- left, do: IO.puts("#{entry}: left, change by hand\n    #{credit}")

    %{
      entries: length(results),
      lines: results |> Enum.map(&length(&1.lines)) |> Enum.sum(),
      failed: Enum.count(results, &match?(%{result: {:error, _}}, &1)),
      left: length(left)
    }
  end

  defp full_stop_result(:dry_run), do: "would change"
  defp full_stop_result(:ok), do: "changed"
  defp full_stop_result({:error, message}), do: "REFUSED, #{message}"

  @doc """
  Replaces the painting the sets in `set_ids` show with the JPEG at
  `path`, a file on the machine the release runs in (see
  `LumenViae.Curation.ArtworkReplacement`). A set whose painting comes
  from its author replaces the author's portrait, once for every set
  under that author. New key, new 480/960/1600 variants; the old objects
  stay in the bucket. Takes `dry_run: true`, `focal: {x, y}` and
  `attribution: [source_url: ..., ...]`. Always dry-run first:

      /app/bin/lumen_viae eval 'LumenViae.Release.replace_artwork([59, 65], "/tmp/faber.jpg", dry_run: true)'
      /app/bin/lumen_viae eval 'LumenViae.Release.replace_artwork([59, 65], "/tmp/faber.jpg")'

  Prints and returns one `{:ok | :error, message}` per record, naming the
  before and after URLs. To roll back, download the before URL and run
  the task again with that file.
  """
  def replace_artwork(set_ids, path, opts \\ []) when is_list(set_ids) and is_binary(path) do
    case File.read(path) do
      {:ok, binary} ->
        load_app()
        start_audio_clients()

        results =
          Enum.flat_map(repos(), fn repo ->
            {:ok, results, _} =
              Ecto.Migrator.with_repo(repo, fn _repo ->
                LumenViae.Curation.ArtworkReplacement.run(
                  set_ids,
                  binary,
                  Keyword.take(opts, [:dry_run, :focal, :attribution]) ++ @operator
                )
              end)

            results
          end)

        for {status, message} <- results, do: IO.puts("#{status}: #{message}")
        results

      {:error, reason} ->
        message = "Could not read #{path}: #{:file.format_error(reason)}"
        IO.puts("error: #{message}")
        [{:error, message}]
    end
  end

  @doc """
  Records the spoken Rosary's prayers, announcements and verses with
  ElevenLabs, skipping every clip already in the bucket. Takes the options
  of `LumenViae.Curation.RosaryAudioGeneration.run/1` (`voices:`, `kinds:`,
  `force:`, `dry_run:`), plus `wait: false`. The clips go to S3, not to a
  table; the database holds only the jobs, which the running app records
  (see "Recording jobs from a release task" below). A dry run touches no
  database:

      /app/bin/lumen_viae eval 'LumenViae.Release.generate_rosary_audio(dry_run: true)'
      /app/bin/lumen_viae eval 'LumenViae.Release.generate_rosary_audio()'
  """
  def generate_rosary_audio(opts \\ []) do
    load_app()
    start_audio_clients()

    run = fn opts ->
      opts
      |> Keyword.put(:progress, &print_progress/1)
      |> LumenViae.Curation.RosaryAudioGeneration.run()
    end

    if opts[:dry_run] do
      run.(opts)
    else
      for repo <- repos() do
        {:ok, _, _} = Ecto.Migrator.with_repo(repo, fn _repo -> with_audio_jobs(opts, run) end)
      end
    end

    :ok
  end

  # Recording jobs from a release task.
  #
  # `eval` starts the release without the application, so there is no Oban
  # here to run jobs, and no queue on this node to run them on. The task
  # starts an Oban that only inserts (AudioJobs.start_inserter/0), enqueues
  # under one batch, and the running app records them on its elevenlabs
  # queue. Then, unless wait: false, it reads the batch from the jobs table
  # every five seconds until every job has finished, and prints the
  # failures. That keeps working when the task is run detached (setsid -f,
  # output to a log file): nothing it waits on is in this process.
  defp with_audio_jobs(opts, fun) do
    LumenViae.Curation.AudioJobs.start_inserter()
    batch = LumenViae.Curation.AudioJobs.new_batch()
    {wait?, opts} = Keyword.pop(opts, :wait, true)
    result = fun.(Keyword.put(opts, :batch, batch))

    if wait? and not Keyword.get(opts, :dry_run, false) do
      IO.puts("Waiting for the recordings (batch #{batch}); they run on the app's queue")
      LumenViae.Curation.AudioJobs.follow(batch, &IO.puts/1)
    end

    result
  end

  defp print_results(results) do
    Enum.each(results, fn
      {:ok, message} -> IO.puts("OK    " <> message)
      {:warning, message} -> IO.puts("WARN  " <> message)
      {:error, message} -> IO.puts("ERROR " <> message)
    end)

    results
  end

  @doc """
  Creates a console admin and prints a generated password, once. Nothing
  stores the password in the clear, so copy it before closing the shell.

      /app/bin/lumen_viae eval 'LumenViae.Release.create_admin("you@example.com")'

  Returns `{:ok, password}` or `{:error, summary}` (an address that is
  already an admin, say). Runs with `authorize?: false`: there is no admin
  to act as before the first one exists, and whoever holds this shell
  already holds the database.
  """
  def create_admin(email) when is_binary(email) do
    password = LumenViae.Accounts.generate_password()

    with_repo(fn ->
      case LumenViae.Accounts.create_admin(email, password, authorize?: false) do
        {:ok, admin} ->
          print_password("Created admin #{admin.email}", password)
          {:ok, password}

        {:error, error} ->
          IO.puts("ERROR could not create admin #{email}: #{Exception.message(error)}")
          {:error, Exception.message(error)}
      end
    end)
  end

  @doc """
  Replaces an admin's password with a generated one, prints it once, and
  signs that admin out everywhere.

      /app/bin/lumen_viae rpc 'LumenViae.Release.reset_admin_password("you@example.com")'

  Run it with `rpc`, inside the running app, not `eval`. Either way every
  token the admin holds is revoked. Only inside the running app can it also
  close the console tabs they already have open (`LumenViaeWeb.AdminSockets`);
  under `eval` those tabs keep working until they next mount a page.

  Returns `{:ok, password}`, `{:error, :not_found}` for an address that is
  not an admin, or `{:error, message}` when the lookup or the update itself
  fails. `authorize?: false` for the reason `create_admin/1`
  gives.
  """
  def reset_admin_password(email) when is_binary(email) do
    password = LumenViae.Accounts.generate_password()

    with_repo(fn ->
      case LumenViae.Accounts.get_admin_by_email(email, authorize?: false) do
        {:ok, admin} ->
          replace_password(admin, password)

        {:error, %Ash.Error.Invalid{errors: [%Ash.Error.Query.NotFound{}]}} ->
          IO.puts("ERROR no admin with the email #{email}")
          {:error, :not_found}

        {:error, error} ->
          IO.puts("ERROR could not look up #{email}: #{Exception.message(error)}")
          {:error, Exception.message(error)}
      end
    end)
  end

  # The admin exists, so a failure here is not "no such admin": say what it
  # was, so the operator fixes it rather than retrying another address.
  defp replace_password(admin, password) do
    case LumenViae.Accounts.set_admin_password(admin, password, authorize?: false) do
      {:ok, admin} ->
        disconnect_sockets(admin)
        print_password("New password for #{admin.email}", password)
        {:ok, password}

      {:error, error} ->
        IO.puts(
          "ERROR could not reset the password for #{admin.email}: #{Exception.message(error)}"
        )

        {:error, Exception.message(error)}
    end
  end

  # Only a running app has an endpoint to broadcast through; a bare `eval`
  # node does not, and is not in the cluster either.
  defp disconnect_sockets(admin) do
    if Process.whereis(LumenViaeWeb.Endpoint) do
      LumenViaeWeb.AdminSockets.disconnect(admin)
    else
      IO.puts("WARN  not inside the running app: open console tabs stay open until they reload")
    end
  end

  defp print_password(heading, password) do
    IO.puts("""
    #{heading}.
    Password (shown once, not stored anywhere in the clear):

        #{password}
    """)
  end

  # Runs `fun` with the repo started, as every task here must in a bare
  # `eval` node, and returns its result.
  @doc """
  The job queues, by state, as the console's System screen counts them.
  On the Droplet, in a shell set up as docs/PROD_ACCESS.md, "Opening the shell", says:

      docker compose exec app /app/bin/lumen_viae rpc 'LumenViae.Release.jobs_summary()'

  `rpc` runs it inside the app; `eval` works too, starting the repo itself.
  The other job functions below take the same two routes. Prints, and
  answers `:ok`.
  """
  def jobs_summary do
    with_jobs(fn ->
      IO.puts(LumenViae.Ops.Report.queues())
      IO.puts("")
      IO.puts(LumenViae.Ops.Report.schedule(LumenViae.Ops.schedule()))
    end)
  end

  @doc "The most recent failed jobs, each with the first line of its last error."
  def job_failures(limit \\ 10) do
    with_jobs(fn ->
      IO.puts(LumenViae.Ops.Report.failures(LumenViae.Ops.recent_failures(limit)))
    end)
  end

  @doc """
  Makes failed jobs available again: one of `id: 42`, `queue: "geolocation"`
  or `worker: "LumenViae.Office.Jobs.WarmCache"`. The last two take every
  retryable or discarded job of theirs; a cancelled one is left alone.

  A job on the paid recording queue is refused: one cancelled as possibly
  billed left nothing at its key, so a retry would pay ElevenLabs again.
  Read `job_failures/1`, check the key, and record it again from the
  console or the audio task, which checks S3 first.

      /app/bin/lumen_viae rpc 'LumenViae.Release.retry_jobs(queue: "geolocation")'
  """
  def retry_jobs([{field, _value}] = filter) when field in [:id, :queue, :worker] do
    with_jobs(fn ->
      case LumenViae.Ops.retry_jobs(filter) do
        {:ok, count} -> IO.puts("#{count} job(s) made available again")
        {:error, :not_found} -> IO.puts("ERROR no job with that id")
        {:error, :paid_queue} -> IO.puts("ERROR a paid recording is never retried by hand")
      end
    end)
  end

  @doc """
  Cancels one job. Under `rpc` an executing job is told to stop; under
  `eval`, which is not part of the cluster, it is marked cancelled and the
  attempt already running finishes.
  """
  def cancel_job(id) when is_integer(id) do
    with_jobs(fn ->
      case LumenViae.Ops.cancel_job(id) do
        :ok -> IO.puts("Job #{id} cancelled")
        {:error, :not_found} -> IO.puts("ERROR no job with that id")
      end
    end)
  end

  @doc """
  Enqueues one of the crontab's workers now, as the console's Run now does.

      /app/bin/lumen_viae rpc 'LumenViae.Release.run_scheduled_job("LumenViae.Office.Jobs.WarmCache")'
  """
  def run_scheduled_job(worker) when is_binary(worker) do
    with_jobs(fn ->
      case LumenViae.Ops.run_scheduled_job(worker, @operator) do
        {:ok, id} ->
          IO.puts("Queued #{worker} as job #{id}; the app's queue runs it")

        {:error, %{errors: errors}} ->
          IO.puts("ERROR #{Enum.map_join(errors, "; ", & &1.message)}")
      end
    end)
  end

  @doc """
  The console dashboard's headline numbers as JSON lines, one object per
  line, for an agent checking a page's figure against production without
  signing in:

      /app/bin/lumen_viae rpc 'LumenViae.Release.summary()'

  Counts only: completions by period (`Rosary.period/1`, as the dashboard
  counts them) and by surface, aloud and country over the last 30 days,
  the library's size, and the job queues by state. No row, address, city,
  email or secret, and it writes nothing. Prints, and answers `:ok`.
  """
  def summary do
    with_repo(fn ->
      opts = [authorize?: false]
      completions = LumenViae.Rosary.completion_summary(opts)
      places = LumenViae.Rosary.completion_locations(30, opts)

      lines = [
        %{
          section: "release",
          commit: LumenViae.Ops.Health.commit(),
          version: LumenViae.Ops.Health.version()
        },
        Map.put(completions, :section, "completions"),
        %{
          section: "completions_30_days",
          total: places.total,
          located: places.located,
          sources: Map.new(places.sources, fn {source, n} -> {source || "unrecorded", n} end),
          prayed_aloud:
            Map.new(places.prayed_aloud, fn {aloud, n} ->
              {if(is_nil(aloud), do: "unknown", else: to_string(aloud)), n}
            end),
          countries:
            places.countries
            |> Enum.take(10)
            |> Map.new(&{&1.country_code || &1.country, &1.count})
        },
        %{
          section: "library",
          meditation_sets: length(LumenViae.Rosary.list_meditation_sets!(opts)),
          hidden_sets: MapSet.size(LumenViae.Rosary.hidden_meditation_set_ids(opts)),
          meditations: LumenViae.Rosary.count_meditations(opts),
          archived_meditations: LumenViae.Rosary.count_archived_meditations(opts)
        }
        | Enum.map(
            LumenViae.Ops.queues(),
            &%{section: "queue", queue: &1.queue, counts: &1.counts}
          )
      ]

      Enum.each(lines, &IO.puts(Jason.encode!(&1)))
      :ok
    end)
  end

  @doc """
  Lists the completions and devotion counts that scripts and tests left in
  the figures, and changes nothing:

      /app/bin/lumen_viae rpc 'LumenViae.Release.scripted_counts()'

  It finds what did not say it was either app or the website (the surface
  `other`): scripts, and any real client with an agent we do not know.
  `prefixes: ["203.0.113.0"]` adds the completions from a network you know
  runs tests, the real ones from there included. Read the list first; then
  the same call with `delete: true` looks again and deletes all it finds,
  for good. Page views are not
  listed: see `LumenViae.Rosary.ScriptedCounts`.
  """
  def scripted_counts(opts \\ []) do
    opts = Keyword.validate!(opts, prefixes: [], delete: false)

    with_repo(fn ->
      found = LumenViae.Rosary.list_scripted_counts(opts[:prefixes], @operator)

      for row <- found.completions do
        IO.puts(
          "completion #{row.id}  #{row.completed_at}  #{row.source || "unrecorded"}  " <>
            "#{row.form}  #{row.ip_prefix || "no address"}  #{row.city || "no place"}"
        )
      end

      for row <- found.devotions do
        IO.puts("devotion #{row.id}  #{row.day}  #{row.event}  counted #{row.count}")
      end

      IO.puts(
        "#{length(found.completions)} completion(s), #{length(found.devotions)} devotion row(s)"
      )

      if opts[:delete] == true do
        LumenViae.Rosary.delete_scripted_counts(found, @operator)
        IO.puts("Deleted.")
      else
        IO.puts(
          "Nothing deleted. With delete: true, the same search runs again and deletes what it finds."
        )
      end

      :ok
    end)
  end

  # Inside the running app (rpc) the repo and Oban are already up; under
  # eval, the repo is started here and Oban as an inserter that runs no
  # queues (AudioJobs.start_inserter/0), so a job made available is run by
  # the app, not by this shell.
  defp with_jobs(fun) do
    with_repo(fn ->
      LumenViae.Curation.AudioJobs.start_inserter()
      fun.()
      :ok
    end)
  end

  defp with_repo(fun) do
    load_app()
    [repo | _] = repos()
    {:ok, result, _apps} = Ecto.Migrator.with_repo(repo, fn _repo -> fun.() end)
    result
  end

  defp print_progress({:started, total}), do: IO.puts("Processing #{total} item(s)")

  defp print_progress({:item_finished, index, total, {status, message}}) do
    prefix =
      case status do
        :ok -> "OK   "
        :warning -> "WARN "
        :error -> "ERROR"
      end

    IO.puts("#{prefix} [#{index}/#{total}] #{message}")
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    # Many platforms require SSL when connecting to the database
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end

  # `bin/lumen_viae eval` boots a bare node with no applications started,
  # but the audio pipeline needs Req, which carries both ElevenLabs and
  # ExAws's S3 uploads (config :ex_aws, http_client). Without these, the
  # first audio row would crash the eval node with a noproc instead of
  # degrading to a warning.
  defp start_audio_clients do
    for app <- [:req, :ex_aws] do
      {:ok, _} = Application.ensure_all_started(app)
    end

    :ok
  end
end
