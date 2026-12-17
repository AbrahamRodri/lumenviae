// Quiet music under the Rosary said aloud, as the apps play it (Abraham,
// 16 Dec 2026: "piano and strings 20db and soft pad 18db no dip").
//
// Two tracks by Kevin MacLeod (CC BY 4.0) and Tsorthan Grove's lofi "Sleepy
// Head" (CC0; Abraham, 17 Dec 2026: "sleepy head add it"), each a loop with its seam
// crossfaded into the file, served from priv/static/audio/music. The
// reader's choice is kept in this browser ("none" by default), under the
// apps' raw values. The level is fixed: the files are levelled to
// -16 LUFS and the voice's recordings sit near -21, so a gain of 0.056
// puts Piano and Strings and Sleepy Head 20 dB under the voice and 0.071 puts the Soft
// Pad 18 dB under. The music never dips under the words.
//
// Each track is a looping Audio element routed through one Web Audio gain:
// iOS Safari ignores an element's volume, and a decoded buffer of a
// four-minute track would take some 90 MB on a phone. The files are served
// from this site, so the routing raises no CORS question. Safari starts an
// AudioContext only from a tap, so the one context is shared by every
// player on the page and woken by any tap, and again when the page comes
// back or a call ends. The music always plays at 1x, whatever the
// prayers' speed.

const KEY = "lv:pray:music"
const FADE_IN = 3
const FADE_OUT = 4

export const TRACKS = {
  pianoStrings: { url: "/audio/music/piano-strings.mp3", gain: 0.056 },
  softPad: { url: "/audio/music/soft-pad.mp3", gain: 0.071 },
  sleepyHead: { url: "/audio/music/sleepy-head.mp3", gain: 0.056 }
}

export function savedChoice() {
  try {
    const value = window.localStorage.getItem(KEY)
    return value in TRACKS ? value : "none"
  } catch (_blocked) {
    return "none"
  }
}

function saveChoice(choice) {
  try {
    window.localStorage.setItem(KEY, choice)
  } catch (_blocked) {
    // Private browsing: the choice lasts for this page only.
  }
}

// One context and one element per track for the whole page: an element can
// be routed into Web Audio only once, and a context begun from a tap stays
// usable across the LiveView's remounts.
let shared = null
const players = new Set()

function context() {
  if (shared) return shared
  const Context = window.AudioContext || window.webkitAudioContext
  if (!Context) return null
  shared = { ctx: new Context(), tracks: new Map() }
  const resume = () => {
    if (shared.ctx.state !== "running") shared.ctx.resume().catch(() => {})
    // A track the browser refused before a tap gets its chance now.
    for (const player of players) {
      const entry = player.wanted && player.playingChoice && shared.tracks.get(player.playingChoice)
      if (entry && entry.owner === player && entry.element.paused) entry.element.play().catch(() => {})
    }
  }
  // Any tap may start the context; a page come back or a call ended
  // ("interrupted" on iOS) needs it started again while music is wanted.
  document.addEventListener("pointerdown", resume, true)
  document.addEventListener("click", resume, true)
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible" && wanted()) resume()
  })
  shared.ctx.addEventListener("statechange", () => {
    if (wanted()) resume()
  })
  return shared
}

function wanted() {
  for (const player of players) if (player.wanted && player.choice !== "none") return true
  return false
}

function track(choice) {
  const page = context()
  if (!page) return null
  if (page.tracks.has(choice)) return page.tracks.get(choice)
  const element = new Audio(TRACKS[choice].url)
  element.loop = true
  element.preload = "none"
  element.playsInline = true
  let gain = null
  try {
    const source = page.ctx.createMediaElementSource(element)
    gain = page.ctx.createGain()
    gain.gain.value = 0
    source.connect(gain)
    gain.connect(page.ctx.destination)
  } catch (_unrouted) {
    return null
  }
  const entry = { element, gain, stopAt: null, owner: null }
  page.tracks.set(choice, entry)
  return entry
}

export class BackgroundMusic {
  constructor() {
    this.choice = savedChoice()
    this.wanted = false
    this.muted = false
    this.playingChoice = null
    players.add(this)
  }

  // The Rosary's voice is (or is about to be) heard.
  play() {
    this.wanted = true
    this.sync()
  }

  // The Rosary paused: the music fades away with it.
  pause() {
    this.wanted = false
    this.fadeOut(0.6)
  }

  // The last Amen: the music fades out slowly.
  finish() {
    this.wanted = false
    this.fadeOut(FADE_OUT)
  }

  setMuted(muted) {
    this.muted = muted
    this.applyLevel(0.3)
  }

  choose(choice) {
    if (choice !== "none" && !(choice in TRACKS)) return
    this.choice = choice
    saveChoice(choice)
    if (this.playingChoice && this.playingChoice !== choice) this.fadeOut(1.2)
    this.sync()
  }

  destroy() {
    this.wanted = false
    this.fadeOut(0.3)
    players.delete(this)
  }

  // Called inside a tap where it can be, so Safari lets both the context
  // and the element start.
  sync() {
    if (!this.wanted || this.choice === "none") return
    const page = context()
    if (!page) return
    if (page.ctx.state !== "running") page.ctx.resume().catch(() => {})
    const entry = track(this.choice)
    if (!entry) return
    if (entry.stopAt) {
      clearTimeout(entry.stopAt)
      entry.stopAt = null
    }
    const fresh = this.playingChoice !== this.choice
    this.playingChoice = this.choice
    // The newest player on the page owns the track: an old one leaving
    // after a remount must not fade it.
    entry.owner = this
    if (entry.element.paused) {
      // No music is better than a Rosary held up for it.
      entry.element.play().catch(() => {})
    }
    this.applyLevel(fresh ? FADE_IN / 3 : 0.2)
  }

  // Eases the gain to where it belongs: the track's level, or nothing when
  // muted. The time constant is a third of the fade, so it is nearly there.
  applyLevel(seconds) {
    if (!this.playingChoice || !shared) return
    const entry = shared.tracks.get(this.playingChoice)
    if (!entry || entry.owner !== this) return
    const target = this.muted ? 0 : TRACKS[this.playingChoice].gain
    const now = shared.ctx.currentTime
    entry.gain.gain.cancelScheduledValues(now)
    entry.gain.gain.setTargetAtTime(target, now, Math.max(seconds, 0.01))
  }

  fadeOut(seconds) {
    if (!this.playingChoice || !shared) return
    const entry = shared.tracks.get(this.playingChoice)
    this.playingChoice = null
    if (!entry || entry.owner !== this) return
    const now = shared.ctx.currentTime
    entry.gain.gain.cancelScheduledValues(now)
    entry.gain.gain.setTargetAtTime(0, now, seconds / 3)
    if (entry.stopAt) clearTimeout(entry.stopAt)
    entry.stopAt = setTimeout(() => {
      entry.stopAt = null
      entry.element.pause()
    }, seconds * 1000 + 200)
  }
}
