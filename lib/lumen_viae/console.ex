defmodule LumenViae.Console do
  @moduledoc """
  What the admin console does that is more than one action on one record,
  as generic actions an admin's Claude can call as tools at `/mcp`
  (docs/MCP.md): arranging a set, relabelling or archiving several records
  at once, reading and undoing history, importing a CSV, recording a
  meditation, and the dashboard's reports.

  It owns no tables. Its resources are tools over `LumenViae.Rosary`'s
  interface and the curation services, called as the admin who asked, so
  the policies and the version history are theirs. The tools that are one
  action on one record are declared on `LumenViae.Rosary` itself.

  `LumenViae.Console.Attention` is shared with the dashboard.
  """
  use Ash.Domain, otp_app: :lumen_viae, extensions: [AshAi]

  alias LumenViae.Console.{Catalogue, Recordings, Reports}

  tools do
    tool :arrange_set, Catalogue, :arrange_set do
      description "Makes a set hold exactly the given meditations, prayed in the given order. Use it to add, move, replace or remove: send the whole list as it should end up. A set is 5 meditations long, the Seven Sorrows 7."
      annotations destructive_hint: true, idempotent_hint: true
    end

    tool :relabel_sets, Catalogue, :relabel_sets do
      description "Gives several sets the same labels, replacing the ones they have. All of them or none."
      annotations destructive_hint: true, idempotent_hint: true
    end

    tool :archive_meditations, Catalogue, :archive_meditations do
      description "Takes one or more meditations out of circulation, without deleting them. Every set holding one is hidden from the site and the apps until it is restored or replaced. Answers the sets this hides."
      annotations destructive_hint: true
    end

    tool :unarchive_meditations, Catalogue, :unarchive_meditations do
      description "Puts one or more archived meditations back in circulation."
      annotations destructive_hint: false
    end

    tool :list_paintings, Catalogue, :list_paintings do
      description "Lists every painting in use, with its address and credit, and whether it is served. One that is not served still needs a description or a licence."
      annotations read_only_hint: true
    end

    tool :list_paintings_to_replace, Catalogue, :list_paintings_to_replace do
      description "Lists the paintings in use that an admin marked on the Images screen as needing a better image, the latest marked first: what each shows, its address and credit, and mark_id. Find a better public-domain painting for each; uploading it clears the mark."
      annotations read_only_hint: true
    end

    tool :read_history, Catalogue, :read_history do
      description "Reads the versions of a meditation, set, author, mystery, painting or entry of the Prayer Book, newest first: who changed it, when, and the record as it stood after."
      annotations read_only_hint: true
    end

    tool :restore_version, Catalogue, :restore_version do
      description "Puts a record's text fields back as they stood in one of its versions (read_history). The restore is itself a version, so it can be undone. A set's meditations, artwork and recordings are not part of it."
      annotations destructive_hint: true
    end

    tool :check_import, Recordings, :check_import do
      description "Checks a CSV of meditations and sets without writing anything. Answers each row's errors and warnings, the new sets, and how many characters a voice would record. Required columns: mystery_name, content. Optional: title, author, source, audio_filename, set_name, set_category, set_description, set_author, set_source, set_labels, order."
      annotations read_only_hint: true
    end

    tool :import_meditations, Recordings, :import_meditations do
      description "Imports a CSV that check_import passes; if any row fails, none is written. Text only unless record is true, which records every row with an audio_filename in every voice and costs money: ask the admin first, and show them check_import's warnings, since a filename another meditation already uses has its recording replaced. A text-only import keeps each audio_filename, so record_meditation can record it later."
      annotations destructive_hint: true
    end

    tool :record_meditation, Recordings, :record_meditation do
      description "Records a meditation in one voice. Recording costs money, so without confirm_cost it only answers what it would record; ask the admin before confirming. A recording that already speaks the meditation's present text is left as it is and costs nothing. It runs in the background: follow it with recording_progress."
      annotations destructive_hint: true
    end

    tool :recording_progress, Recordings, :recording_progress do
      description "Says how far the recordings of one import or record_meditation call have come, by its batch, and why any failed."
      annotations read_only_hint: true
    end

    tool :spoken_rosary_coverage, Recordings, :spoken_rosary_coverage do
      description "Says, for each voice, how many of the Audio Rosary's clips are recorded and which are missing."
      annotations read_only_hint: true
    end

    tool :needs_attention, Reports, :needs_attention do
      description "The dashboard's working list: what is missing or broken, the worst first, with the sets it names. Start here when asked what needs doing."
      annotations read_only_hint: true
    end

    tool :completions_summary, Reports, :completions_summary do
      description "Rosaries prayed to the end: today, the last 7 and 30 days beside the period before, then for the days asked, by day, set, country and surface."
      annotations read_only_hint: true
    end
  end

  resources do
    resource Catalogue
    resource Recordings
    resource Reports
  end
end
