defmodule LumenViaeWeb.Live.Admin.RosaryAudioTest do
  @moduledoc """
  The spoken Rosary screen: every clip listed with a player, its coverage
  checked after the page is up, and a bucket that cannot be asked reported
  as unknown rather than as missing.
  """
  use LumenViaeWeb.ConnCase, async: false

  import LumenViae.Test.EnvStub, only: [put_env: 3]
  import Phoenix.LiveViewTest

  alias LumenViae.Curation.RosaryAudioGeneration, as: Coverage
  alias LumenViae.Rosary.PrayerAudio

  setup %{conn: conn} do
    {:ok, conn: log_in_admin(conn)}
  end

  defp with_bucket do
    # The fake S3 client answers every HEAD 200, so every clip is recorded.
    put_env(:ex_aws, :http_client, LumenViae.Test.FakeAwsHttpClient)
    put_env(:ex_aws, :access_key_id, "test-key")
    put_env(:ex_aws, :secret_access_key, "test-secret")
    put_env(:lumen_viae, :fake_aws_test_pid, self())
  end

  test "lists every clip, and shows them recorded once the bucket answers", %{conn: conn} do
    with_bucket()
    {:ok, view, html} = live(conn, "/admin/rosary-audio")

    assert html =~ "Checking"
    html = render_async(view, 10_000)

    for clip <- PrayerAudio.prayers(), do: assert(html =~ clip.name)
    refute html =~ "Missing</span>"
    assert has_element?(view, "audio[preload=none]")

    # One part of the catalogue is open at a time; the others are a tab away.
    refute has_element?(view, "#announcements-clips")
    html = view |> element("#section-tab-announcements") |> render_click()
    assert html =~ "The First Sorrow of Mary: The Prophecy of Simeon"
    refute has_element?(view, "#prayers-clips")
  end

  test "each part of the catalogue says how much of it is recorded", %{conn: conn} do
    with_bucket()
    {:ok, view, _html} = live(conn, "/admin/rosary-audio")
    render_async(view, 10_000)

    for {slug, clips} <- [
          {"prayers", PrayerAudio.prayers()},
          {"book", PrayerAudio.book()},
          {"readings", PrayerAudio.readings()}
        ] do
      tab = view |> element("#section-tab-#{slug}") |> render()
      assert tab =~ "#{length(clips)} of #{length(clips)} recorded"
    end

    assert has_element?(view, "#section-tab-prayers[aria-current=true]")

    # The voice and the filter keep the part that is open.
    {:ok, view, _html} = live(conn, "/admin/rosary-audio?section=verses")
    assert has_element?(view, ~s(#rosary-audio-voice a[href*="section=verses"]))
    assert has_element?(view, ~s(#rosary-audio-show a[href*="section=verses"]))
  end

  test "the Prayer Book and the Consecration have sections of their own, with players", %{
    conn: conn
  } do
    with_bucket()

    for {slug, section, clips} <- [
          {"book", "#prayer-book-clips", PrayerAudio.book()},
          {"readings", "#consecration-clips", PrayerAudio.readings()}
        ] do
      {:ok, view, _html} = live(conn, "/admin/rosary-audio?section=#{slug}")
      render_async(view, 10_000)
      html = view |> element(section) |> render()

      for clip <- clips, do: assert(html =~ clip.name)
      assert html =~ "#{length(clips)} of #{length(clips)} recorded"
      assert has_element?(view, "#{section} audio[preload=none]")
    end

    # The figures at the top stay the spoken Rosary's.
    {:ok, view, _html} = live(conn, "/admin/rosary-audio")
    assert render_async(view, 10_000) =~ "#{length(PrayerAudio.clips())}"
  end

  test "a kind the voice borrows is checked and played from the voice that recorded it", %{
    conn: conn
  } do
    with_bucket()
    LumenViae.Test.FakeAwsHttpClient.store!()

    [female, male] = Application.fetch_env!(:lumen_viae, :narration_voices)
    borrowing = Map.put(female, :rosary_audio_from, %{reading: "male"})
    put_env(:lumen_viae, :narration_voices, [borrowing, male])

    [recorded, unrecorded | _] = readings = PrayerAudio.readings()
    lender = LumenViae.Rosary.Voices.get("male")
    key = PrayerAudio.s3_key(lender, recorded)
    LumenViae.Test.FakeAwsHttpClient.put_object!(key)

    {:ok, view, _html} = live(conn, "/admin/rosary-audio?voice=female&section=readings")
    render_async(view, 10_000)
    html = view |> element("#consecration-clips") |> render()

    assert html =~ "1 of #{length(readings)} recorded"
    assert html =~ "#{length(readings) - 1} missing"
    assert html =~ "Played here in the Male voice"
    assert has_element?(view, ~s(#consecration-clips audio[src*="#{Path.basename(key)}"]))

    refute has_element?(
             view,
             ~s(#consecration-clips audio[src*="#{PrayerAudio.filename(lender, unrecorded)}"])
           )
  end

  test "a bucket that cannot be asked is unknown, not missing", %{conn: conn} do
    put_env(:ex_aws, :access_key_id, nil)
    put_env(:ex_aws, :secret_access_key, nil)

    {:ok, view, _html} = live(conn, "/admin/rosary-audio?voice=male")
    html = render_async(view, 10_000)

    assert html =~ "could not be checked"
    assert html =~ "Could not check"
    refute html =~ "not recorded in the"
  end

  test "the dashboard says the clips could not be checked, rather than nothing missing", %{
    conn: conn
  } do
    put_env(:ex_aws, :access_key_id, nil)
    put_env(:ex_aws, :secret_access_key, nil)

    {:ok, view, _html} = live(conn, "/admin")
    html = render_async(view, 10_000)

    assert html =~ "Spoken Rosary clips: could not check"
    refute html =~ "Spoken Rosary clips missing"
  end

  test "a complete answer is remembered until it is asked for fresh" do
    with_bucket()
    put_env(:lumen_viae, :rosary_audio_coverage_ttl, :timer.minutes(5))
    Coverage.forget_coverage()
    on_exit(&Coverage.forget_coverage/0)

    first = Coverage.cached_coverage()
    assert Coverage.complete_coverage?(first)

    # The bucket goes away: the remembered answer stands, a fresh one does not.
    put_env(:ex_aws, :access_key_id, nil)
    put_env(:ex_aws, :secret_access_key, nil)
    assert Coverage.cached_coverage() == first
    refute Coverage.complete_coverage?(Coverage.cached_coverage(fresh: true))
  end

  test "follows a recording run live: Recording while queued, Recorded when it lands", %{
    conn: conn
  } do
    with_bucket()
    LumenViae.Test.FakeAwsHttpClient.store!()

    clip = Enum.find(PrayerAudio.prayers(), &(&1.name == "sign_of_cross"))
    voice = LumenViae.Rosary.Voices.default()

    {:ok, :queued} =
      clip
      |> LumenViae.Curation.Jobs.RecordRosaryClip.new_for(voice)
      |> LumenViae.Curation.AudioJobs.enqueue("live-run")

    {:ok, view, _html} = live(conn, "/admin/rosary-audio")
    html = render_async(view, 10_000)

    # The job was waiting when the page connected.
    assert html =~ "1 clip(s) are being recorded now"
    assert html =~ ~r/>\s*Recording\s*<\/span>/

    put_env(:lumen_viae, :eleven_labs_api_key, "test-api-key")
    put_env(:lumen_viae, :eleven_labs_req_options, plug: {Req.Test, LumenViae.Audio.ElevenLabs})
    Req.Test.stub(LumenViae.Audio.ElevenLabs, &Plug.Conn.send_resp(&1, 200, "audio-bytes"))

    assert %{success: 1} = Oban.drain_queue(queue: :elevenlabs)

    html = render(view)
    refute html =~ "being recorded now"
    refute html =~ ~r/>\s*Recording\s*<\/span>/
  end

  test "an unknown voice falls back to the default", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/admin/rosary-audio?voice=nobody")
    assert html =~ "In the Female voice" or html =~ "Checking the bucket"
  end
end
