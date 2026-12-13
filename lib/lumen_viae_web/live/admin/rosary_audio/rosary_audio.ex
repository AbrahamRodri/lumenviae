defmodule LumenViaeWeb.Live.Admin.RosaryAudio do
  @moduledoc """
  The spoken Rosary, clip by clip, for one voice at a time: whether each
  recording is in the bucket, and a player for listening to it.

  Two jobs. The first is coverage: the app refuses to start a spoken Rosary
  without a Hail Mary and skips any other clip it cannot fetch, so a gap is
  silent in the app and has to be visible somewhere. The second is the
  listening pass - a generation run proves a file exists, not that the
  narrator said "Pontius Pilate" properly - and this is the one screen that
  plays every clip with the words it was meant to say beside it.

  Checking coverage is one HEAD per clip in every voice (the scoped IAM
  user cannot list the bucket), so it runs after the page is up rather than
  holding the mount. The Prayer Book's and the Consecration's recordings
  have sections of their own, checked beside the Rosary rather than with it,
  so the figures at the top stay the Rosary's. A kind the voice borrows
  (its `rosary_audio_from`) is checked and played as the app is served it,
  from the voice that recorded it.

  Recording happens elsewhere - `mix lumen_viae.generate_rosary_audio` or
  its release task enqueue one job per missing clip - and this screen
  follows it live: it reads the clips still waiting once when it connects,
  then listens for every audio job on PubSub, marking a clip "Recording"
  while its job waits and "Recorded" when it lands, without another trip
  to the bucket. See `LumenViae.Curation.AudioJobs`.
  """
  use LumenViaeWeb, :live_view

  alias LumenViae.Curation.{AudioJobs, RosaryAudioGeneration}
  alias LumenViae.Curation.Jobs.RecordRosaryClip
  alias LumenViae.Rosary
  alias LumenViae.Rosary.{PrayerAudio, Voices}
  alias LumenViae.Storage.S3

  # The kinds that are not the spoken Rosary's, and the assign each half of
  # the catalogue keeps its coverage in.
  @library_kinds [:book, :reading]
  @coverages [:coverage, :library_coverage]

  # The page shows one part of the catalogue at a time (`section` in the
  # query string), under a row that says how much of each is recorded.
  @sections [
    {"prayers", "Prayers"},
    {"announcements", "Announcements"},
    {"verses", "Scriptural verses"},
    {"book", "Prayer Book"},
    {"readings", "Consecration"}
  ]
  @default_section "prayers"

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Spoken Rosary")
     |> assign(:voices, Voices.list())
     |> assign(:coverage, nil)
     |> assign(:library_coverage, nil)
     |> assign(:recording, %{})
     |> assign(:clips_by_key, clips_by_key())
     |> start_coverage([])
     |> follow_recordings()}
  end

  # Every clip's key in every voice, so a job's key leads back to the rows
  # it belongs to: one in each voice that is served the recording.
  defp clips_by_key do
    rows = for voice <- Voices.list(), clip <- all_clips(), do: {voice, clip}

    Enum.group_by(
      rows,
      fn {voice, clip} -> PrayerAudio.served_key(voice, clip) end,
      fn {voice, clip} -> {coverage_assign(clip), voice.slug, clip_id(clip)} end
    )
  end

  defp all_clips, do: PrayerAudio.clips() ++ PrayerAudio.clips(@library_kinds)

  defp coverage_assign(%{kind: kind}) when kind in @library_kinds, do: :library_coverage
  defp coverage_assign(_clip), do: :coverage

  defp follow_recordings(socket) do
    if connected?(socket) do
      AudioJobs.subscribe_all()
      worker = inspect(RecordRosaryClip)

      waiting =
        for %{worker: ^worker, key: key} <- AudioJobs.in_flight(), into: %{}, do: {key, :queued}

      assign(socket, :recording, waiting)
    else
      socket
    end
  end

  def handle_params(params, _uri, socket) do
    voice =
      case Voices.fetch(params["voice"] || "") do
        {:ok, voice} -> voice
        {:error, _unknown} -> Voices.default()
      end

    {:noreply,
     socket
     |> assign(:voice, voice)
     |> assign(:filter, if(params["show"] == "missing", do: :missing, else: :all))
     |> assign(
       :section,
       if(Enum.any?(@sections, fn {slug, _name} -> slug == params["section"] end),
         do: params["section"],
         else: @default_section
       )
     )
     |> assign(:version, PrayerAudio.version(voice, PrayerAudio.clips()))
     |> assign(:urls, sign_all(voice))}
  end

  def handle_event("refresh", _params, socket) do
    {:noreply,
     socket
     |> assign(:coverage, nil)
     |> assign(:library_coverage, nil)
     |> start_coverage(fresh: true)}
  end

  def handle_info({:audio_job, %{worker: worker, key: key, status: status}}, socket) do
    if worker == inspect(RecordRosaryClip) do
      {:noreply,
       socket |> update(:recording, &Map.put(&1, key, status)) |> mark_recorded(key, status)}
    else
      {:noreply, socket}
    end
  end

  defp mark_recorded(socket, key, status) when status in [:recorded, :already_recorded] do
    rows = Map.get(socket.assigns.clips_by_key, key, [])

    # The remembered coverage no longer holds; the next open asks again.
    if rows != [], do: RosaryAudioGeneration.forget_coverage()

    Enum.reduce(rows, socket, fn {coverage, slug, id}, socket ->
      if is_map(socket.assigns[coverage]),
        do: update(socket, coverage, &put_in(&1, [Access.key(slug, %{}), id], :recorded)),
        else: socket
    end)
  end

  defp mark_recorded(socket, _key, _status), do: socket

  def handle_async(name, {:ok, coverage}, socket) when name in @coverages do
    by_voice = Map.new(coverage, fn {voice, entries} -> {voice.slug, statuses(entries)} end)
    {:noreply, assign(socket, name, by_voice)}
  end

  def handle_async(name, {:exit, reason}, socket) when name in @coverages do
    {:noreply,
     socket
     |> assign(name, %{})
     |> put_flash(:error, "Could not check the bucket: #{inspect(reason)}")}
  end

  defp start_coverage(socket, opts) do
    if connected?(socket) do
      library_opts = Keyword.put(opts, :kinds, @library_kinds)

      socket
      |> start_async(:coverage, fn -> RosaryAudioGeneration.cached_coverage(opts) end)
      |> start_async(:library_coverage, fn ->
        RosaryAudioGeneration.cached_coverage(library_opts)
      end)
    else
      socket
    end
  end

  defp statuses(entries), do: Map.new(entries, &{&1.clip.name <> ":#{&1.clip.kind}", &1.status})

  # Signing is a local HMAC, not a request, so the whole catalogue costs
  # nothing to sign. The players use preload="none", so nothing is fetched
  # until somebody presses play.
  defp sign_all(voice) do
    ttl = Rosary.audio_url_ttl()

    Map.new(all_clips(), fn clip ->
      url =
        case S3.generate_presigned_url(PrayerAudio.served_key(voice, clip), expires_in: ttl) do
          {:ok, url} -> url
          {:error, _reason} -> nil
        end

      {clip_id(clip), url}
    end)
  end

  ## Template helpers

  def sections, do: @sections

  @doc "The page's address for a voice, a filter and a section, defaults left out."
  def page_path(voice, filter, section) do
    query =
      [voice: voice.slug] ++
        if(filter == :missing, do: [show: "missing"], else: []) ++
        if(section == @default_section, do: [], else: [section: section])

    ~p"/admin/rosary-audio?#{query}"
  end

  @doc "A section's clips."
  def section_clips("prayers"), do: PrayerAudio.prayers()
  def section_clips("announcements"), do: PrayerAudio.announcements()
  def section_clips("verses"), do: PrayerAudio.verses()
  def section_clips("book"), do: PrayerAudio.book()
  def section_clips("readings"), do: PrayerAudio.readings()

  # The Prayer Book and the Consecration are checked apart from the Rosary.
  defp section_coverage(assigns, section) when section in ["book", "readings"],
    do: assigns.library_coverage

  defp section_coverage(assigns, _section), do: assigns.coverage

  def clip_id(clip), do: clip.name <> ":#{clip.kind}"

  def status(nil, _voice, _clip), do: :checking
  def status(coverage, voice, clip), do: get_in(coverage, [voice.slug, clip_id(clip)]) || :unknown

  @doc "A clip's status, or :recording while a job for it waits or retries."
  def status(coverage, voice, clip, recording) do
    case Map.get(recording, PrayerAudio.served_key(voice, clip)) do
      waiting when waiting in [:queued, :retrying] -> :recording
      _done_or_none -> status(coverage, voice, clip)
    end
  end

  @doc "How many clips, across every voice, have a job waiting or retrying."
  def recording_count(recording),
    do: Enum.count(recording, fn {_key, s} -> s in [:queued, :retrying] end)

  def counts(nil, _voice), do: nil

  def counts(coverage, voice) do
    coverage |> Map.get(voice.slug, %{}) |> Map.values() |> Enum.frequencies()
  end

  @doc """
  The Missing tile's figure: the count, or "Could not check" when the
  bucket did not answer for every clip of the voice, which is not zero.
  """
  def missing_value(nil), do: "..."

  def missing_value(counts) when counts == %{}, do: "Could not check"

  def missing_value(counts) do
    if Map.get(counts, :unknown, 0) > 0,
      do: "Could not check",
      else: Map.get(counts, :missing, 0)
  end

  def missing_total(nil), do: nil

  def missing_total(coverage) do
    coverage |> Map.values() |> Enum.flat_map(&Map.values/1) |> Enum.count(&(&1 == :missing))
  end

  def visible?(:all, _status), do: true
  def visible?(:missing, status), do: status in [:missing, :unknown, :recording]

  @doc "The verses, grouped by mystery in catalogue order, with a heading for each."
  def verse_groups do
    announcements = Map.new(PrayerAudio.announcements(), &{&1.mystery, &1.text})

    PrayerAudio.verses()
    |> Enum.chunk_by(& &1.mystery)
    |> Enum.map(fn [first | _] = verses ->
      {first.mystery, Map.fetch!(announcements, first.mystery), verses}
    end)
  end

  @doc "The Consecration's readings, grouped by day, in order."
  def reading_days do
    PrayerAudio.readings()
    |> Enum.chunk_by(& &1.day)
    |> Enum.map(fn [first | _] = readings -> {first.day, readings} end)
  end

  @doc """
  A panel's description, with whose recordings `voice` plays when it borrows
  these clips (all of one kind) from another.
  """
  def describe(description, voice, [clip | _]) do
    case PrayerAudio.served_voice(voice, clip) do
      ^voice -> description
      lender -> "#{description} Played here in the #{lender.name} voice, who recorded them."
    end
  end

  ## Components

  attr :section, :string, required: true
  attr :voice, :any, required: true
  attr :filter, :atom, required: true
  attr :coverage, :map, default: nil
  attr :library_coverage, :map, default: nil

  # Every part of the catalogue with how much of it is recorded; each is
  # the way to its clips.
  defp section_tabs(assigns) do
    tabs =
      for {slug, name} <- sections() do
        clips = section_clips(slug)
        coverage = section_coverage(assigns, slug)
        counts = Enum.frequencies_by(clips, &status(coverage, assigns.voice, &1))

        %{
          slug: slug,
          name: name,
          total: length(clips),
          checked?: not is_nil(coverage),
          recorded: Map.get(counts, :recorded, 0),
          missing: Map.get(counts, :missing, 0),
          unknown: Map.get(counts, :unknown, 0)
        }
      end

    assigns = assign(assigns, :tabs, tabs)

    ~H"""
    <nav
      id="rosary-audio-sections"
      aria-label="Part of the catalogue"
      class="grid gap-3 grid-cols-2 md:grid-cols-3 xl:grid-cols-5 mb-6"
    >
      <.link
        :for={tab <- @tabs}
        id={"section-tab-#{tab.slug}"}
        patch={page_path(@voice, @filter, tab.slug)}
        aria-current={tab.slug == @section && "true"}
        class={[
          "relative block overflow-hidden rounded-xl border px-4 py-3 transition-all",
          if(tab.slug == @section,
            do: "bg-admin-surface border-navy shadow-admin-raised",
            else:
              "bg-admin-surface/60 border-admin-hairline hover:bg-admin-surface hover:border-admin-hairline-strong"
          )
        ]}
      >
        <i :if={tab.slug == @section} class="absolute inset-x-0 top-0 h-1 bg-gold" aria-hidden="true"></i>
        <p class="text-sm font-semibold text-admin-ink">{tab.name}</p>
        <p class="text-[0.8125rem] text-admin-ink-soft mt-0.5">
          {if tab.checked?, do: "#{tab.recorded} of #{tab.total} recorded", else: "Checking"}
        </p>
        <div class="h-1.5 rounded-full bg-admin-sunken mt-2 overflow-hidden" aria-hidden="true">
          <div
            class={["h-full rounded-full", if(tab.missing > 0, do: "bg-danger", else: "bg-positive")]}
            style={"width: #{if tab.total > 0, do: tab.recorded / tab.total * 100, else: 0}%"}
          >
          </div>
        </div>
        <p :if={tab.missing > 0} class="text-xs font-medium text-danger-strong mt-1.5">
          {tab.missing} missing
        </p>
        <p :if={tab.missing == 0 and tab.unknown > 0} class="text-xs text-caution-strong mt-1.5">
          {tab.unknown} could not be checked
        </p>
      </.link>
    </nav>
    """
  end

  attr :clips, :list, required: true
  attr :coverage, :map, default: nil
  attr :recording, :map, default: %{}
  attr :voice, :any, required: true
  attr :urls, :map, required: true
  attr :filter, :atom, required: true

  defp clip_table(assigns) do
    assigns =
      assign(
        assigns,
        :rows,
        for(
          clip <- assigns.clips,
          status = status(assigns.coverage, assigns.voice, clip, assigns.recording),
          visible?(assigns.filter, status),
          do: {clip, status}
        )
      )

    ~H"""
    <p :if={@rows == []} class="px-5 py-4 text-sm text-admin-ink-soft">
      Every clip here is recorded.
    </p>
    <table :if={@rows != []} class="admin-table w-full">
      <tbody>
        <tr :for={{clip, status} <- @rows}>
          <td class="align-top">
            <div class="flex flex-wrap items-center gap-x-2.5 gap-y-1">
              <p :if={clip.title} class="font-medium text-admin-ink">{clip.title}</p>
              <p class="font-mono text-xs text-admin-ink-soft">{clip.name}</p>
              <p :if={clip.reference} class="text-xs text-admin-ink-soft">{clip.reference}</p>
              <.status_badge status={status} />
            </div>
            <p class="text-sm text-admin-ink-soft leading-relaxed max-w-3xl mt-1.5">
              {PrayerAudio.speech_text(clip)}
            </p>
          </td>
          <td class="w-72 align-top">
            <audio
              :if={@urls[clip_id(clip)] && status not in [:missing, :recording]}
              controls
              preload="none"
              src={@urls[clip_id(clip)]}
              class="w-full h-8"
            />
          </td>
        </tr>
      </tbody>
    </table>
    """
  end

  attr :status, :atom, required: true

  defp status_badge(%{status: :recorded} = assigns),
    do: ~H[<.admin_badge tone="green">Recorded</.admin_badge>]

  defp status_badge(%{status: :missing} = assigns),
    do: ~H[<.admin_badge tone="red">Missing</.admin_badge>]

  defp status_badge(%{status: :recording} = assigns),
    do: ~H[<.admin_badge tone="gold">Recording</.admin_badge>]

  defp status_badge(%{status: :checking} = assigns),
    do: ~H[<.admin_badge>Checking</.admin_badge>]

  defp status_badge(assigns),
    do: ~H[<.admin_badge tone="amber" title="S3 could not be asked">Unknown</.admin_badge>]

  attr :clips, :list, required: true
  attr :coverage, :map, default: nil
  attr :voice, :any, required: true

  defp group_status(assigns) do
    assigns =
      assign(
        assigns,
        :missing,
        Enum.count(assigns.clips, &(status(assigns.coverage, assigns.voice, &1) == :missing))
      )

    ~H"""
    <.admin_badge :if={@missing > 0} tone="red">{@missing} missing</.admin_badge>
    """
  end

  attr :clips, :list, required: true
  attr :coverage, :map, default: nil
  attr :voice, :any, required: true

  # How much of a section is recorded, for the Prayer Book and the
  # Consecration, which the figures at the top leave out.
  defp section_status(assigns) do
    counts = Enum.frequencies_by(assigns.clips, &status(assigns.coverage, assigns.voice, &1))

    assigns =
      assign(assigns,
        recorded: Map.get(counts, :recorded, 0),
        unknown: Map.get(counts, :unknown, 0)
      )

    ~H"""
    <.admin_badge :if={is_nil(@coverage)}>Checking</.admin_badge>
    <.group_status clips={@clips} coverage={@coverage} voice={@voice} />
    <.admin_badge :if={@unknown > 0} tone="amber" title="S3 could not be asked">
      {@unknown} could not be checked
    </.admin_badge>
    <span :if={@coverage} class="text-xs text-admin-ink-faint">
      {@recorded} of {length(@clips)} recorded
    </span>
    """
  end
end
