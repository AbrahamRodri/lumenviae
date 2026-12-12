defmodule LumenViae.Console.Attention do
  @moduledoc """
  What is standing between the library and being finished: the rows of the
  dashboard's "Needs attention" panel and of the MCP server's
  `needs_attention` tool, so the two never disagree.

  Each row is `%{count:, tone:, label:, description:, link:, names:}`, the
  link being the console page already filtered to what it counts. `:display`
  stands in for a count nobody could take.

  Only live content is reported on. A hidden set is one problem, listed once
  under the reason it is hidden, not counted again under every heading.
  """

  alias LumenViae.Curation.RosaryAudioGeneration
  alias LumenViae.Ops
  alias LumenViae.Rosary
  alias LumenViae.Rosary.Artwork

  @doc """
  Every open row, the worst first. Asks the audio bucket which spoken Rosary
  clips exist (remembered for a few minutes), so it can take some seconds.
  """
  def all(opts) do
    spoken_rosary = spoken_rosary_status(RosaryAudioGeneration.cached_coverage())
    rank(spoken_rosary(spoken_rosary) ++ jobs() ++ library(snapshot(opts), opts))
  end

  @doc "Only the rows with something to do, the worst first."
  def rank(rows) do
    rows
    |> Enum.reject(&(&1.count == 0))
    |> Enum.sort_by(&{tone_rank(&1.tone), -&1.count})
  end

  defp tone_rank("danger"), do: 0
  defp tone_rank(_caution), do: 1

  @doc "What the library holds, for `library/2` and the dashboard's figures."
  def snapshot(opts) do
    hidden_ids = Rosary.hidden_meditation_set_ids(opts)

    {hidden_sets, live_sets} =
      opts
      |> Rosary.list_meditation_sets!()
      |> Enum.split_with(&MapSet.member?(hidden_ids, &1.id))

    %{
      live_sets: live_sets,
      hidden_sets: hidden_sets,
      set_stats: Rosary.meditation_set_stats(opts),
      mysteries: Rosary.list_mysteries!(opts),
      mystery_counts: Rosary.active_meditation_counts_by_mystery(opts),
      authors: Rosary.list_authors!(opts)
    }
  end

  @doc """
  What `RosaryAudioGeneration`'s coverage says: `{:missing, count}`, or
  `:unchecked` when the bucket did not answer for every clip, rather than
  looking like nothing is missing.
  """
  def spoken_rosary_status(coverage) do
    if RosaryAudioGeneration.complete_coverage?(coverage) do
      missing =
        coverage
        |> Enum.flat_map(fn {_voice, entries} -> entries end)
        |> Enum.count(&(&1.status == :missing))

      {:missing, missing}
    else
      :unchecked
    end
  end

  @doc "The spoken Rosary's row, from its status, or `:checking` while nobody knows."
  def spoken_rosary({:missing, count}) do
    [
      %{
        count: count,
        tone: "danger",
        label: "Spoken Rosary clips missing",
        description:
          "Prayers, announcements or verses not recorded in a narration voice. " <>
            "The app skips them, and will not pray aloud at all without a Hail Mary. " <>
            "Ask the team to record them.",
        link: "/admin/rosary-audio?show=missing",
        names: []
      }
    ]
  end

  # Counted as one issue, shown as "?": nobody knows how many are missing.
  def spoken_rosary(:unchecked) do
    [
      %{
        count: 1,
        display: "?",
        tone: "caution",
        label: "Spoken Rosary clips: could not check",
        description:
          "The audio bucket did not answer for every clip, so missing clips cannot be counted. " <>
            "System shows whether the bucket is reachable.",
        link: "/admin/rosary-audio",
        names: []
      }
    ]
  end

  def spoken_rosary(:checking), do: []

  @doc """
  The background jobs that need a person: one discarded has used every
  attempt and will not run again on its own, so it is a danger row; one
  retrying will, so it is a caution. Completed and cancelled jobs are
  nobody's work and are not counted.
  """
  def jobs do
    queues = Ops.queues()
    count = fn state -> queues |> Enum.map(&Map.get(&1.counts, state, 0)) |> Enum.sum() end
    queues_with = fn state -> for q <- queues, Map.get(q.counts, state, 0) > 0, do: q.queue end

    [
      %{
        count: count.("discarded"),
        tone: "danger",
        label: "Background jobs discarded",
        description:
          "Used every attempt in the last seven days and will not run again on their own. " <>
            "System shows each one's error; retry them once the cause is fixed.",
        link: "/admin/jobs/jobs?state=discarded",
        names: queues_with.("discarded")
      },
      %{
        count: count.("retryable"),
        tone: "caution",
        label: "Background jobs retrying",
        description:
          "Failed an attempt and are waiting to try again. Worth a look if the number grows.",
        link: "/admin/jobs/jobs?state=retryable",
        names: queues_with.("retryable")
      }
    ]
  end

  @doc """
  The library's rows, from a `snapshot/1`. Only what represents work to do:
  how many sets are hidden or meditations archived is not here, so that no
  rows means nothing is left rather than a number nobody can drive to zero.
  """
  def library(snapshot, opts) do
    %{live_sets: live_sets, hidden_sets: hidden_sets, set_stats: set_stats} = snapshot
    missing_artwork = Enum.filter(live_sets, &(Rosary.artwork_state(&1) == :missing))
    unserved_artwork = Enum.filter(live_sets, &(Rosary.artwork_state(&1) == :unpublishable))

    {empty_sets, archived_sets} =
      Enum.split_with(hidden_sets, &(meditation_count(&1, set_stats) == 0))

    [
      row(
        length(Rosary.public_meditation_ids_missing_audio(opts)),
        "Meditations without narration",
        "Active meditations in a live set with no audio file. The app has nothing to play.",
        "/admin/meditations?audio=without&status=active"
      )
      |> Map.put(:tone, "danger"),
      row(
        length(Rosary.meditation_ids_missing_a_voice(opts)),
        "Meditations missing a voice",
        "Have an audio file but no recording in every narration voice. " <>
          "Ask the team to record the missing voices.",
        "/admin/meditations?audio=missing_voice&status=active"
      ),
      row(
        missing_artwork,
        "Live sets without artwork",
        "No painting of their own and no linked author portrait to fall back on.",
        "/admin/meditation-sets?artwork=missing"
      ),
      row(
        unserved_artwork,
        "Artwork uploaded but not served",
        "A painting is saved but still needs a description and a licence.",
        "/admin/meditation-sets?artwork=unpublishable"
      ),
      row(
        empty_sets,
        "Sets with no meditations yet",
        "Kept off the site and the app until they are given their first meditation.",
        "/admin/meditation-sets?visibility=empty"
      ),
      row(
        Enum.filter(live_sets, &partial?(&1, set_stats)),
        "Partially filled sets",
        "Live sets with the wrong meditation count for their category.",
        "/admin/meditation-sets?completeness=incomplete"
      ),
      row(
        Enum.filter(live_sets, &(&1.labels == [])),
        "Live sets without labels",
        "The app files these under \"More\" instead of a filter chip.",
        "/admin/meditation-sets?label=none"
      ),
      row(
        archived_sets,
        "Sets hidden by an archived meditation",
        "Withdrawn from the site and the app because they contain an archived meditation.",
        "/admin/meditation-sets?visibility=archived"
      ),
      row(
        Rosary.count_meditations_not_in_any_set(opts),
        "Meditations in no set",
        "Active meditations that never appear in the app or on the site.",
        "/admin/meditations?set=none"
      ),
      row(
        Enum.filter(snapshot.mysteries, &(Map.get(snapshot.mystery_counts, &1.id, 0) == 0)),
        "Mysteries without a meditation",
        "Nothing has been written for these mysteries yet.",
        "/admin/mysteries?meditations=none"
      ),
      row(
        Enum.reject(snapshot.authors, &Artwork.publishable?/1),
        "Authors without a served portrait",
        "Their sets cannot inherit a portrait until one is uploaded and described.",
        "/admin/authors?portrait=missing"
      )
    ]
  end

  defp row(records, label, description, link) when is_list(records) do
    %{row(length(records), label, description, link) | names: Enum.map(records, & &1.name)}
  end

  defp row(count, label, description, link) do
    %{
      count: count,
      tone: "caution",
      label: label,
      description: description,
      link: link,
      names: []
    }
  end

  defp partial?(set, stats) do
    count = meditation_count(set, stats)
    count > 0 and count != Rosary.expected_meditation_count(set.category)
  end

  # A set with no memberships has no entry.
  defp meditation_count(set, stats) do
    case Map.get(stats, set.id) do
      %{meditation_count: count} -> count
      nil -> 0
    end
  end
end
