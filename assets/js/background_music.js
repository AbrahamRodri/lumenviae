// Quiet music under the Rosary said aloud, as the apps play it (Abraham,
// 16 Dec 2026: "piano and strings 20db and soft pad 18db no dip").
//
// Two tracks by Kevin MacLeod (CC BY 4.0), each a loop with its seam
// crossfaded into the file, served from priv/static/audio/music. The
// reader's choice is kept in this browser ("none" by default), under the
// apps' raw values. The level is fixed: the files are levelled to
// -16 LUFS and the voice's recordings sit near -21, so a gain of 0.056
// puts Piano and Strings 20 dB under the voice and 0.071 puts the Soft
// Pad 18 dB under. The music never dips under the words.
//
// Played through Web Audio, not an Audio element: a looping buffer has no
// gap at its seam, and iOS Safari ignores an element's volume. The file is
// fetched from this site, so no CORS question arises. The music always
// plays at 1x, whatever the prayers' speed.

const KEY = "lv:pray:music"
const FADE_IN = 3
const FADE_OUT = 4

export const TRACKS = {
  pianoStrings: { url: "/audio/music/piano-strings.mp3", gain: 0.056 },
  softPad: { url: "/audio/music/soft-pad.mp3", gain: 0.071 }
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

const buffers = new Map()

export class BackgroundMusic {
  constructor() {
    this.choice = savedChoice()
    this.wanted = false
    this.muted = false
    this.ctx = null
    this.source = null
    this.gain = null
    this.playingChoice = null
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
    if (this.playingChoice !== choice) this.fadeOut(1.2)
    this.sync()
  }

  destroy() {
    this.wanted = false
    this.stopSource()
    if (this.ctx) this.ctx.close().catch(() => {})
    this.ctx = null
  }

  context() {
    if (this.ctx) return this.ctx
    const Context = window.AudioContext || window.webkitAudioContext
    if (!Context) return null
    this.ctx = new Context()
    return this.ctx
  }

  async sync() {
    if (!this.wanted || this.choice === "none") return
    const ctx = this.context()
    if (!ctx) return
    if (ctx.state === "suspended") ctx.resume().catch(() => {})
    if (this.source && this.playingChoice === this.choice) {
      this.applyLevel(0.6)
      return
    }
    const choice = this.choice
    const buffer = await this.load(choice)
    if (!buffer || !this.wanted || this.choice !== choice || this.ctx !== ctx) return
    if (this.source && this.playingChoice === choice) return

    const gain = ctx.createGain()
    gain.gain.value = 0
    gain.connect(ctx.destination)
    const source = ctx.createBufferSource()
    source.buffer = buffer
    source.loop = true
    source.connect(gain)
    source.start()
    this.source = source
    this.gain = gain
    this.playingChoice = choice
    this.applyLevel(FADE_IN / 3)
  }

  async load(choice) {
    if (buffers.has(choice)) return buffers.get(choice)
    try {
      const response = await fetch(TRACKS[choice].url)
      if (!response.ok) return null
      const data = await response.arrayBuffer()
      const ctx = this.context()
      const buffer = await new Promise((resolve, reject) =>
        ctx.decodeAudioData(data, resolve, reject)
      )
      buffers.set(choice, buffer)
      return buffer
    } catch (_failed) {
      // No music is better than a Rosary held up for it.
      return null
    }
  }

  // Eases the gain to where it belongs: the track's level, or nothing when
  // muted. The time constant is a third of the fade, so it is nearly there.
  applyLevel(seconds) {
    if (!this.gain || !this.ctx || !this.playingChoice) return
    const target = this.muted ? 0 : TRACKS[this.playingChoice].gain
    const now = this.ctx.currentTime
    this.gain.gain.cancelScheduledValues(now)
    this.gain.gain.setTargetAtTime(target, now, Math.max(seconds, 0.01))
  }

  fadeOut(seconds) {
    if (!this.source || !this.ctx) return
    const { source, gain, ctx } = this
    const now = ctx.currentTime
    gain.gain.cancelScheduledValues(now)
    gain.gain.setTargetAtTime(0, now, seconds / 3)
    try {
      source.stop(now + seconds)
    } catch (_stopped) {
      // Already stopped.
    }
    this.source = null
    this.gain = null
    this.playingChoice = null
  }

  stopSource() {
    if (!this.source) return
    try {
      this.source.stop()
    } catch (_stopped) {
      // Already stopped.
    }
    this.source = null
    this.gain = null
    this.playingChoice = null
  }
}
