defmodule LumenViae.Curation.RosaryAudioGeneration do
  @moduledoc """
  Records the spoken Rosary (`LumenViae.Rosary.PrayerAudio`) with
  ElevenLabs, once per narration voice, by enqueueing one
  `LumenViae.Curation.Jobs.RecordRosaryClip` job per clip that is not in
  the bucket yet. The jobs do the recording, on the rate-limited
  `elevenlabs` queue; see `LumenViae.Curation.AudioJobs`.

  Nothing touches the meditation tables: the catalogue is fixed content,
  and which clips exist is answered by S3 itself. Because every key
  carries a hash of what was spoken and how, a clip already at its key is
  already right, so a run skips it by default. An interrupted run is
  simply run again, and a reworded prayer is recorded without re-recording
  anything else.

  Used by `mix lumen_viae.generate_rosary_audio` and
  `LumenViae.Release.generate_rosary_audio/1`; `coverage/1` answers the
  admin console's "is every clip recorded" from the same keys.

  ## Options

    * `:voices` - slugs of the voices to record (default: every configured
      voice, each leaving out the kinds it borrows from another voice in
      its `rosary_audio_from`; a voice named here records every kind
      asked for, borrowed or not, which is how a borrow is replaced)
    * `:kinds` - any of `:prayer`, `:announcement`, `:verse`, `:book`,
      `:reading` (default: the spoken Rosary's three)
    * `:force` - record and replace clips that already exist
    * `:dry_run` - say what would be recorded and how many characters it
      would cost, without enqueueing anything, calling ElevenLabs or
      writing to S3. Existence is still checked with a read-only HEAD when
      AWS credentials are present, so the count is what a real run would
      spend.
    * `:batch` - the batch the jobs are enqueued under
      (`AudioJobs.new_batch/0` by default); pass one to wait on it or
      follow its progress
    * `:progress` - a 1-arity function receiving `{:started, total}` and
      `{:item_finished, index, total, result}` events, one per clip, as
      each is checked and enqueued

  Returns `{:ok | :warning | :error, message}` tuples, one per clip, like
  `LumenViae.Curation.AudioRegeneration`. `:ok` is a clip queued for
  recording (or, in a dry run, one that would be), and its message gives
  the characters it will cost. A clip skipped because it exists is a
  warning, so the summary counts it as skipped. An unknown voice fails the
  whole run before anything is queued.
  """

  alias LumenViae.Curation.AudioJobs
  alias LumenViae.Curation.Jobs.RecordRosaryClip
  alias LumenViae.Rosary.{PrayerAudio, Voices}
  alias LumenViae.Storage.S3

  # S3 HEADs at once while checking which clips exist. Reads only; nothing
  # here calls ElevenLabs.
  @check_concurrency 16

  def run(opts \\ []) do
    progress = Keyword.get(opts, :progress, fn _event -> :ok end)
    opts = AudioJobs.with_batch(opts)

    case resolve_voices(Keyword.get(opts, :voices)) do
      {:ok, voices} ->
        clips = PrayerAudio.clips(Keyword.get(opts, :kinds))
        named? = Keyword.get(opts, :voices) not in [nil, []]

        work =
          for voice <- voices,
              clip <- clips,
              named? or PrayerAudio.served_voice(voice, clip) == voice,
              do: {voice, clip}

        total = length(work)
        progress.({:started, total})

        # The HEADs run concurrently and touch no database. A slow one is
        # killed and reported as unchecked rather than taking the run down.
        # The enqueues then run one at a time, here, so a release task's
        # two-connection pool is never asked for sixteen at once.
        work
        |> Task.async_stream(
          fn {voice, clip} -> existing(PrayerAudio.s3_key(voice, clip), opts) end,
          max_concurrency: @check_concurrency,
          timeout: :timer.seconds(60),
          on_timeout: :kill_task,
          ordered: true
        )
        |> Enum.zip(work)
        |> Enum.with_index(1)
        |> Enum.map(fn {{outcome, {voice, clip}}, index} ->
          existing =
            case outcome do
              {:ok, existing} -> existing
              {:exit, reason} -> {:error, {:check_failed, reason}}
            end

          result = process(voice, clip, existing, opts)
          progress.({:item_finished, index, total, result})
          result
        end)

      {:error, message} ->
        progress.({:started, 1})
        result = {:error, message}
        progress.({:item_finished, 1, 1, result})
        [result]
    end
  end

  @doc """
  Which of every voice's clips are in the bucket, for the admin console.

  One HEAD per clip, because the scoped IAM user cannot list the bucket.
  Returns `[{voice, [%{clip, key, status}]}]` in voice then catalogue
  order, where `status` is `:recorded`, `:missing`, or `:unknown` when S3
  could not be asked - no credentials, or a network failure - so a
  laptop without `.env` never reports the whole Rosary as missing.

  `:kinds` names the kinds to check, as in `run/1` (default: the spoken
  Rosary's three). `key` is the recording the voice is served
  (`PrayerAudio.served_key/2`), so a clip a voice borrows is recorded when
  the voice it borrows from has recorded it.
  """
  def coverage(opts \\ []) do
    voices = Voices.list()
    clips = PrayerAudio.clips(Keyword.get(opts, :kinds))
    work = for voice <- voices, clip <- clips, do: {voice, clip}

    # One probe first: without credentials every HEAD fails the same way,
    # and asking 500 times only fills the log with the same warning.
    {probe_voice, probe_clip} = hd(work)

    case S3.audio_exists?(PrayerAudio.served_key(probe_voice, probe_clip)) do
      {:error, _reason} -> all_unknown(voices, clips)
      {:ok, _exists?} -> check_each(voices, work, opts)
    end
  end

  @doc """
  `coverage/1`, remembered for five minutes
  (`config :lumen_viae, :rosary_audio_coverage_ttl`, in milliseconds; the
  suite sets 0), so the dashboard and the Spoken Rosary page do not send a
  HEAD per clip on every open and Refresh. Only a complete answer is
  remembered: one with any `:unknown` clip is asked again next time.
  `fresh: true` asks S3 now. Each `:kinds` asked for is remembered on its
  own.
  """
  def cached_coverage(opts \\ []) do
    with false <- Keyword.get(opts, :fresh, false),
         {at, coverage} <- Map.get(remembered(), Keyword.get(opts, :kinds)),
         true <- System.monotonic_time(:millisecond) - at < coverage_ttl() do
      coverage
    else
      _fresh_missing_or_stale -> remember_coverage(opts)
    end
  end

  defp coverage_ttl,
    do: Application.get_env(:lumen_viae, :rosary_audio_coverage_ttl, :timer.minutes(5))

  # Kinds asked for => `{at, coverage}`. Two checks landing at once may lose
  # one answer, which is only asked for again.
  defp remembered, do: :persistent_term.get({__MODULE__, :coverage}, %{})

  @doc "Forgets the remembered coverage, after a clip is recorded."
  def forget_coverage, do: :persistent_term.erase({__MODULE__, :coverage})

  @doc """
  Whether a coverage answer is complete: every clip in every voice was
  asked and answered. `false` means the check could not run (no
  credentials, S3 down, a timeout), which is not the same as nothing
  missing.
  """
  def complete_coverage?(coverage) do
    Enum.all?(coverage, fn {_voice, entries} -> Enum.all?(entries, &(&1.status != :unknown)) end)
  end

  defp remember_coverage(opts) do
    coverage = coverage(Keyword.delete(opts, :fresh))

    if complete_coverage?(coverage) do
      :persistent_term.put(
        {__MODULE__, :coverage},
        Map.put(
          remembered(),
          Keyword.get(opts, :kinds),
          {System.monotonic_time(:millisecond), coverage}
        )
      )
    end

    coverage
  end

  defp all_unknown(voices, clips) do
    for voice <- voices do
      {voice,
       Enum.map(clips, &%{clip: &1, key: PrayerAudio.served_key(voice, &1), status: :unknown})}
    end
  end

  defp check_each(voices, work, opts) do
    results =
      work
      |> Task.async_stream(
        fn {voice, clip} ->
          key = PrayerAudio.served_key(voice, clip)

          status =
            case S3.audio_exists?(key) do
              {:ok, true} -> :recorded
              {:ok, false} -> :missing
              {:error, _reason} -> :unknown
            end

          {voice.slug, %{clip: clip, key: key, status: status}}
        end,
        max_concurrency: Keyword.get(opts, :concurrency, 16),
        timeout: :timer.seconds(30),
        # A HEAD that hangs is that clip unknown, not the whole check lost.
        on_timeout: :kill_task,
        ordered: true
      )
      |> Enum.zip(work)
      |> Enum.map(fn
        {{:ok, result}, _work} ->
          result

        {{:exit, _timeout}, {voice, clip}} ->
          {voice.slug, %{clip: clip, key: PrayerAudio.served_key(voice, clip), status: :unknown}}
      end)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

    Enum.map(voices, &{&1, Map.get(results, &1.slug, [])})
  end

  defp resolve_voices(slugs) when slugs in [nil, []], do: {:ok, Voices.list()}

  defp resolve_voices(slugs) do
    case Enum.reject(slugs, &Voices.valid?/1) do
      [] -> {:ok, Enum.map(slugs, &Voices.get/1)}
      unknown -> {:error, "Unknown voice(s): #{Enum.join(unknown, ", ")}"}
    end
  end

  defp process(voice, clip, existing, opts) do
    key = PrayerAudio.s3_key(voice, clip)
    characters = clip |> PrayerAudio.speech_text() |> String.length()
    label = "#{voice.slug} #{clip.kind} #{clip.name}"

    case existing do
      true ->
        {:warning, "#{label}: already recorded at #{key}, skipped"}

      false ->
        if opts[:dry_run] do
          {:ok, "#{label}: would record #{characters} characters to #{key}"}
        else
          enqueue(clip, voice, label, key, characters, opts)
        end

      {:error, reason} ->
        {:error, "#{label}: could not check #{key}: #{inspect(reason)}"}
    end
  end

  # With --force nothing is looked up; a dry run that cannot reach S3
  # assumes the clip is missing, which overstates the cost rather than
  # hiding it.
  defp existing(key, opts) do
    if opts[:force] do
      false
    else
      case {S3.audio_exists?(key), opts[:dry_run] == true} do
        {{:ok, exists?}, _dry_run} -> exists?
        {{:error, _reason}, true} -> false
        {{:error, reason}, false} -> {:error, reason}
      end
    end
  end

  defp enqueue(clip, voice, label, key, characters, opts) do
    case clip
         |> RecordRosaryClip.new_for(voice, force: opts[:force] == true)
         |> AudioJobs.enqueue(opts[:batch]) do
      {:ok, :queued} ->
        {:ok, "#{label}: queued to record #{characters} characters to #{key}"}

      {:ok, :already_queued} ->
        {:warning, "#{label}: already queued for #{key}, skipped"}

      {:error, reason} ->
        {:error, "#{label}: could not queue #{key}: #{format_reason(reason)}"}
    end
  end

  defp format_reason(reason) when is_binary(reason), do: reason
  defp format_reason(reason), do: inspect(reason)
end
