// Prays a whole Rosary aloud: every prayer, announcement and meditation of
// the set, one clip after another with a breath between them.
//
// The script comes from the server (LumenViae.Rosary.PrayerAudio.script/3,
// the same order the iOS app prays in) as data-script: a list of
// {url, kind, lines, caption, pause_ms, page, screen}, where page and
// screen are where the prayer page shows that step, kind is what is heard
// (a meditation, a prayer, a verse, an announcement) and lines its timed
// lines ({text, start, end}, in seconds), or null where the recording has
// none. The hook owns playback. Each time the voice reaches another screen
// it tells the LiveView
// ("spoken_at"), which turns the page, or moves the bead when counting on
// the screen; when the reader moves themselves the LiveView sends
// "spoken_seek" and the voice follows. Seeks are numbered, and every
// "spoken_at" carries the number of the last one heard, so the LiveView can
// tell a report sent before the reader's latest move from one sent after.
//
// As the app's simple Rosary does, it starts on its own (the tap on Pray
// that opened the page lets a browser play; a page opened cold waits for
// Play); the prayers are heard at the reader's speed, kept in this browser,
// and a meditation always at its own; and the speaker mutes it without
// stopping it, the Rosary moving on at the recording's pace. Where a
// recording is timed, the line being read is lit on the page
// ([data-timed] [data-line], from LumenViaeWeb.Live.Pray.PrayerText) and
// kept in view, whether muted or not; with no timings nothing is lit.
//
// Destroyed (a voice, form or closing prayer changed), the hook lets
// go of everything the page outlives: the clip, the lock-screen controls
// and any timer, and a late callback finds it dead and does nothing.
//
// It begins after a stillness, as the apps do (Stillness; Abraham, 16 Dec
// 2026: "lets start with just the stillness before"): the first word comes
// three seconds after the prayer page opened, while the page comes up out
// of the dark (stillness-rise in app.css). Once, as the page opens: a
// player remounted later, a tap on Play and every prayer after the first
// keep their own timing.
//
// Quiet music may play under it (BackgroundMusic, chosen in the Voice
// sheet's Music row and kept in this browser): it follows the voice, on
// with Play, away with Pause, muted with the speaker, and fades out after
// the last Amen.
//
// Clips play through an Audio element rather than fetch(): the audio bucket
// sends no CORS headers, and a media element does not need them.
import { relinquish as putAwayChant, session as chantSession } from "../chant_session"
import { BackgroundMusic } from "../background_music"
import { FOLLOW, pageScroll, placeRead } from "../scroll"

const MEDIA_ACTIONS = ["play", "pause", "previoustrack", "nexttrack"]
const RATE_KEY = "lv:pray:prayer-rate"
const RATES = [0.8, 0.9, 1, 1.1, 1.2, 1.3]
const STILLNESS_MS = 3000

// When each prayer page opened, by its element: it outlives the player,
// which is remounted for another voice, form or closing prayer.
const opened = new WeakMap()

// What is left of the stillness of the page this player is on.
function stillnessLeft(el) {
  const surface = el.closest("#prayer")
  if (!surface) return 0
  if (!opened.has(surface)) opened.set(surface, performance.now())
  return Math.max(0, STILLNESS_MS - (performance.now() - opened.get(surface)))
}

// A read that fails (private mode, storage off) is no choice made.
function savedRate() {
  try {
    const rate = Number(window.localStorage.getItem(RATE_KEY))
    return RATES.includes(rate) ? rate : 1
  } catch (_blocked) {
    return 1
  }
}

function saveRate(rate) {
  try {
    window.localStorage.setItem(RATE_KEY, String(rate))
  } catch (_blocked) {
    // Kept for this page only.
  }
}

export default {
  mounted() {
    this.steps = JSON.parse(this.el.dataset.script || "[]")
    this.index = 0
    this.loadedIndex = null
    this.lastScreen = null
    this.playing = false
    this.finished = false
    this.timer = null
    this.stillTimer = null
    this.seek = 0
    this.dead = false
    this.rate = savedRate()
    this.litLine = null

    const start = Number(this.el.dataset.startScreen || 0)
    const at = this.steps.findIndex((step) => step.screen >= start)
    if (at >= 0) this.index = at

    this.audio = new Audio()
    this.audio.preload = "auto"
    this.prefetch = new Audio()
    this.prefetch.preload = "auto"

    this.playButton = this.el.querySelector("[data-play]")
    this.pauseButton = this.el.querySelector("[data-pause]")
    this.playButton.addEventListener("click", () => this.play())
    this.pauseButton.addEventListener("click", () => this.pause())

    // The speaker sits in the top bar, outside the player, and outlives it:
    // a player remounted for another voice takes up its state.
    this.muteButton = document.querySelector("[data-mute]")
    this.onMuteClick = () => this.toggleMute()
    if (this.muteButton) {
      this.audio.muted = this.muteButton.getAttribute("aria-pressed") === "true"
      this.muteButton.addEventListener("click", this.onMuteClick)
    }

    this.music = new BackgroundMusic()
    this.music.setMuted(this.audio.muted)
    // The music buttons sit in the Voice sheet, outside the player.
    this.onMusicClick = (event) => {
      const button = event.target.closest && event.target.closest("[data-prayer-music]")
      if (!button) return
      this.music.choose(button.dataset.prayerMusic)
      if (this.playing) this.music.play()
      this.showMusic()
    }
    document.addEventListener("click", this.onMusicClick)
    this.showMusic()

    // The speed buttons sit in the settings pane, outside the player.
    this.onRateClick = (event) => {
      const button = event.target.closest && event.target.closest("[data-prayer-rate]")
      if (!button) return
      const rate = Number(button.dataset.prayerRate)
      if (!RATES.includes(rate)) return
      this.rate = rate
      saveRate(rate)
      this.applyRate()
      this.showRate()
    }
    document.addEventListener("click", this.onRateClick)
    this.showRate()

    this.audio.addEventListener("timeupdate", () => this.light())
    // A line held back for the reader's hand is not gone back to once the
    // voice has stopped.
    this.audio.addEventListener("pause", () => pageScroll().forget())

    this.audio.addEventListener("ended", () => this.advance())
    // The Rosary aloud takes the speakers: a chant still singing from the
    // Chant Library is put away, as the app's claim does. This Audio is not
    // in the page, so the site's document-wide listener does not hear it.
    this.audio.addEventListener("play", () => {
      if (chantSession.active) putAwayChant()
    })
    // A clip that will not load is skipped, as the app does, rather than
    // stopping the Rosary on a bead.
    this.audio.addEventListener("error", () => {
      if (this.playing) this.advance()
    })

    this.handleEvent("spoken_seek", ({ screen, seek }) => {
      if (typeof seek === "number") this.seek = seek
      this.seekScreen(screen)
    })
    // Remounted by a tap (another voice, form or closing prayer chosen),
    // the LiveView says so, and it starts.
    this.handleEvent("spoken_play", () => this.play())
    this.setUpMediaSession()
    this.render()
    // Starts on its own. A browser that refuses sound before a tap (a page
    // opened from a link or a reload) leaves the Play button showing.
    this.autostart()
  },

  // The first start, which nobody tapped: Pause shows only once the clip
  // actually sounds, so a browser that blocks autoplay never shows Pause
  // over silence while it decides.
  // The clip is loaded at once and said after the stillness.
  autostart() {
    if (this.dead || this.steps.length === 0) return
    if (this.loadedIndex !== this.index) this.load()
    // The music comes up through the stillness, as in the apps.
    this.music.play()
    const quiet = stillnessLeft(this.el)
    if (quiet > 0) {
      this.stillTimer = setTimeout(() => this.sound(), quiet)
      return
    }
    this.sound()
  },

  sound() {
    this.stillTimer = null
    if (this.dead || this.playing || this.finished) return
    if (this.loadedIndex !== this.index) this.load()
    this.audio
      .play()
      .then(() => {
        if (this.dead || this.playing) return
        this.playing = true
        this.music.play()
        this.render()
      })
      .catch(() => {
        // The browser held the voice back until a tap: so is the music.
        if (!this.playing) this.music.pause()
      })
  },

  destroyed() {
    this.dead = true
    this.playing = false
    clearTimeout(this.timer)
    clearTimeout(this.stillTimer)
    document.removeEventListener("click", this.onRateClick)
    document.removeEventListener("click", this.onMusicClick)
    this.music.destroy()
    if (this.muteButton) this.muteButton.removeEventListener("click", this.onMuteClick)
    this.unlight()
    this.audio.pause()
    for (const audio of [this.audio, this.prefetch]) {
      audio.removeAttribute("src")
      audio.load()
    }
    if ("mediaSession" in navigator) {
      const session = navigator.mediaSession
      for (const action of MEDIA_ACTIONS) {
        try {
          session.setActionHandler(action, null)
        } catch (_unsupported) {
          // Never set, so nothing to clear.
        }
      }
      session.metadata = null
      session.playbackState = "none"
    }
  },

  // Starts the loaded clip. A browser that will not play without a gesture
  // stops the Rosary and shows Play; a clip interrupted by the next one
  // loading (AbortError) is not a refusal and leaves it playing.
  start() {
    this.audio.play().catch((error) => {
      if (this.dead || error?.name === "AbortError") return
      this.playing = false
      this.music.pause()
      this.render()
    })
  },

  play() {
    if (this.dead || this.steps.length === 0) return
    clearTimeout(this.stillTimer)
    this.stillTimer = null
    if (this.finished) {
      this.finished = false
      this.index = 0
      this.lastScreen = null
    }
    if (this.loadedIndex !== this.index) this.load()
    this.playing = true
    this.music.play()
    this.start()
    this.render()
  },

  pause() {
    this.playing = false
    clearTimeout(this.timer)
    clearTimeout(this.stillTimer)
    this.stillTimer = null
    this.audio.pause()
    this.music.pause()
    this.render()
  },

  // The lock screen's back and forward move a whole prayer, so a Hail Mary
  // missed while distracted can be said again.
  step(offset) {
    if (this.dead) return
    const next = Math.min(Math.max(this.index + offset, 0), this.steps.length - 1)
    clearTimeout(this.timer)
    this.finished = false
    this.index = next
    this.load()
    if (this.playing) this.start()
    this.render()
  },

  advance() {
    if (this.dead) return
    const pause = this.steps[this.index]?.pause_ms ?? 700
    this.index += 1
    this.unlight()

    if (this.index >= this.steps.length) {
      this.playing = false
      this.finished = true
      this.music.finish()
      this.render()
      return
    }

    clearTimeout(this.timer)
    this.timer = setTimeout(() => {
      if (!this.playing || this.dead) return
      this.load()
      this.start()
      this.render()
    }, pause)
    this.render()
  },

  // A screen with nothing to play (a meditation with no narration) starts
  // the voice at the next one that has.
  seekScreen(screen) {
    if (this.dead || typeof screen !== "number") return
    const at = this.steps.findIndex((step) => step.screen >= screen)
    if (at < 0) return
    clearTimeout(this.timer)
    this.finished = false
    this.index = at
    this.lastScreen = this.steps[at].screen
    this.load()
    if (this.playing) this.start()
    this.render()
  },

  load() {
    const step = this.steps[this.index]
    if (this.dead || !step) return
    this.loadedIndex = this.index
    this.audio.src = step.url
    this.applyRate()
    this.unlight()

    const next = this.steps[this.index + 1]
    if (next && next.url !== step.url) this.prefetch.src = next.url

    if (step.screen !== this.lastScreen) {
      this.lastScreen = step.screen
      this.pushEvent("spoken_at", { page: step.page, screen: step.screen, seek: this.seek })
    }
  },

  // The prayers at the reader's speed; a meditation always at its own, as
  // the app hears it. Its pitch is kept, so a faster prayer is not higher.
  applyRate() {
    const step = this.steps[this.index]
    const rate = step && step.kind === "meditation" ? 1 : this.rate
    this.audio.preservesPitch = true
    this.audio.playbackRate = rate
    this.audio.defaultPlaybackRate = rate
  },

  showRate() {
    for (const button of document.querySelectorAll("[data-prayer-rate]")) {
      button.setAttribute("aria-pressed", String(Number(button.dataset.prayerRate) === this.rate))
    }
  },

  showMusic() {
    for (const button of document.querySelectorAll("[data-prayer-music]")) {
      button.setAttribute("aria-pressed", String(button.dataset.prayerMusic === this.music.choice))
    }
  },

  toggleMute() {
    if (!this.muteButton) return
    this.audio.muted = !this.audio.muted
    this.music.setMuted(this.audio.muted)
    this.muteButton.setAttribute("aria-pressed", String(this.audio.muted))
    this.muteButton.setAttribute("aria-label", this.audio.muted ? "Unmute" : "Mute")
    this.muteButton.querySelector("[data-speaker-on]").classList.toggle("hidden", this.audio.muted)
    this.muteButton.querySelector("[data-speaker-off]").classList.toggle("hidden", !this.audio.muted)
  },

  // The line the recording is on, lit where the page shows those words: on
  // the screen this step belongs to, in the block of its kind of words.
  // Between lines the last one read stays lit; before the first, none.
  light() {
    if (this.dead) return
    const step = this.steps[this.index]
    if (!step || !step.lines || this.loadedIndex !== this.index) return this.unlight()

    const block = document.querySelector(
      `[data-screen="${step.screen}"] [data-timed="${step.kind}"]`
    )
    if (!block) return this.unlight()

    const time = this.audio.currentTime
    let line = -1
    step.lines.forEach((timed, index) => {
      if (timed.start <= time) line = index
    })
    if (line < 0) return this.unlight()

    const key = `${step.screen}:${step.kind}:${line}`
    const words = block.querySelectorAll(`[data-line="${line}"]`)
    // Re-lit each time, since a render of the page clears the class.
    for (const word of block.querySelectorAll("[data-line].is-read")) {
      if (word.dataset.line !== String(line)) word.classList.remove("is-read")
    }
    for (const word of words) word.classList.add("is-read")

    if (words.length === 0) return
    const fresh = key !== this.litLine
    this.litLine = key
    this.keepInView(words, step.lines[line], time, step.kind, fresh)
  },

  // A long prayer is not shrunk to fit: the page moves with the line, as
  // the app's does, so the lit line stays in the upper half of the screen.
  // A line already there is left alone, so short prayers never move. The
  // travel, Reduce Motion and giving way to the reader's hand are the
  // site's one scroll (scroll.js): a prayer's lines at its quicker
  // setting, a meditation's prose at its calmer one.
  //
  // A line is lit whole, and a meditation's line is a sentence that can
  // run past the foot of a phone. One taller than the band is followed
  // down as it is read: the place the voice has reached is taken from how
  // much of the line's time has passed, and kept in view like a line.
  keepInView(words, timed, time, kind, fresh) {
    const how = kind === "meditation" ? FOLLOW.reading : FOLLOW.words
    const top = words[0].getBoundingClientRect().top
    const height = words[words.length - 1].getBoundingClientRect().bottom - top
    const place = placeRead(
      { top, height, view: window.innerHeight, start: timed.start, end: timed.end, time },
      how
    )
    if (place !== null) pageScroll().follow(place, how)
    else if (fresh) pageScroll().follow(words[0], how)
  },

  unlight() {
    this.litLine = null
    for (const word of document.querySelectorAll("[data-timed] [data-line].is-read")) {
      word.classList.remove("is-read")
    }
  },

  render() {
    if (this.dead) return
    const step = this.steps[Math.min(this.index, this.steps.length - 1)]

    this.playButton.classList.toggle("hidden", this.playing)
    this.pauseButton.classList.toggle("hidden", !this.playing)

    if ("mediaSession" in navigator && step && typeof MediaMetadata !== "undefined") {
      navigator.mediaSession.metadata = new MediaMetadata({
        title: this.finished ? "Amen" : step.caption,
        artist: this.el.dataset.setName || "Lumen Viae",
        album: "The Holy Rosary"
      })
      navigator.mediaSession.playbackState = this.playing ? "playing" : "paused"
    }
  },

  // Lock screen and headphone controls: play, pause, and a prayer back or
  // forward (on the page, Back and Next move a bead and the voice follows).
  setUpMediaSession() {
    if (!("mediaSession" in navigator)) return
    const session = navigator.mediaSession
    const handlers = {
      play: () => this.play(),
      pause: () => this.pause(),
      previoustrack: () => this.step(-1),
      nexttrack: () => this.step(1)
    }
    for (const [action, handler] of Object.entries(handlers)) {
      try {
        session.setActionHandler(action, handler)
      } catch (_unsupported) {
        // Not every browser knows every action.
      }
    }
  }
}
