// The one way the site scrolls by itself. A page that follows a voice,
// travels to a place or opens somewhere other than its top asks this for
// it, in place of scrollTo or scrollIntoView with the browser's own
// "smooth" (which differs by browser, cannot be tuned, and starts again
// from a standstill whenever the target changes). The Rosary page, the
// book player and the two reading-place hooks are on it.
//
//   import { pageScroll, FOLLOW, GO_TO } from "../scroll"
//
//   pageScroll().follow(line, FOLLOW.words)   // keep what a voice reads in view
//   pageScroll().goTo("top", GO_TO.section)   // travel to a place
//   pageScroll().jump(paragraph)              // be there, with no travel
//
// Three ideas, the same as the apps' ScrollDriver (the research is
// scroll-research.md in the workspace notes):
//
// 1. One chaser that keeps its speed. A critically damped spring is
//    stepped each frame; its place and speed carry over when the target
//    moves, so a new line arriving mid-move bends the travel, never
//    restarts it, and it cannot overshoot from rest.
// 2. Named settings, not numbers, at the call site: FOLLOW.words for the
//    lines of a prayer, FOLLOW.reading for a page of prose, GO_TO.section
//    for a travel. Each says where the thing comes to rest, how quick the
//    spring is, and how far is too far to travel (then it is a jump).
// 3. One rule for the hand. A wheel, a finger that drags or a key that
//    scrolls takes the page at once; following waits `resumeAfter` from
//    the last of them, then goes back to the voice: to the line that
//    arrived meanwhile, or the next one. A tap, or a key that presses a
//    button, scrolls nothing and is not the hand. A travel (goTo) is
//    asked for by the reader, so it is not held back, only cancelled by a
//    later touch.
//
// Reduce Motion, or a page nobody can see, jumps in place of travelling.

// Where the thing followed comes to rest, as a share of the view from its
// top, and the band it may sit in without the page moving at all.
export const FOLLOW = {
  // The lines of a prayer: quick, and back to the voice soon.
  words: { rest: 0.3, band: [0.15, 0.5], response: 0.45, snapBeyond: 1.5, resumeAfter: 2500 },
  // A page of prose read aloud: slower and calmer, and the reader's longer.
  reading: { rest: 0.3, band: [0.15, 0.5], response: 0.9, snapBeyond: 1.5, resumeAfter: 4000 }
}

export const GO_TO = {
  // To a part of the page: its top, or a heading.
  section: { rest: 0, response: 0.5, snapBeyond: 3 }
}

const SCROLL_KEYS = ["ArrowUp", "ArrowDown", "PageUp", "PageDown", "Home", "End", " ", "Spacebar"]
// Where a scrolling key is the control's own: any of them in a field,
// Space on what Space presses.
const FIELDS = "input, select, textarea, [contenteditable]"
const PRESSED_BY_SPACE = "button, summary, [role=button]"
// The longest frame the spring is stepped by, in seconds (two frames at
// 60 a second): after a stalled frame the travel slows, where the exact
// step would cover the whole gap at once.
const LONGEST_FRAME = 1 / 30

// One frame of a critically damped spring, exact for any `dt` (seconds):
// from `pos` moving at `vel` toward `target`. `response` is the spring's,
// in seconds, as SwiftUI's: the smaller, the quicker.
export function springStep(pos, vel, target, dt, response) {
  const omega = (2 * Math.PI) / response
  const offset = pos - target
  const drift = vel + offset * omega
  const decay = Math.exp(-omega * dt)
  return {
    pos: target + (offset + drift * dt) * decay,
    vel: (vel - drift * omega * dt) * decay
  }
}

// Where the page should rest for something whose top is `top` px below
// the view's top now, when the page is at `scrollTop` and already on its
// way to `goal` (or null, at rest). Null when it will sit inside the band
// as things are, so the page is left alone.
export function followTarget({ top, view, scrollTop, goal, room }, how) {
  const resting = goal === null || goal === undefined ? scrollTop : goal
  const atRest = top + (scrollTop - resting)
  if (atRest >= how.band[0] * view && atRest <= how.band[1] * view) return null
  const target = clamp(scrollTop + top - how.rest * view, 0, room)
  return Math.abs(target - resting) < 1 ? null : target
}

// Where a voice has reached in a block it reads from `start` to `end`
// (seconds), in pixels below the top of the view: the block's `top` plus
// the share of its `height` that the share of its time gives. Null for a
// block no taller than the band, which is followed by its top alone.
export function placeRead({ top, height, view, start, end, time }, how) {
  if (height <= (how.band[1] - how.band[0]) * view) return null
  const span = end - start
  const read = span > 0 ? clamp((time - start) / span, 0, 1) : 0
  return top + read * height
}

function clamp(value, low, high) {
  return Math.min(Math.max(value, low), Math.max(low, high))
}

function px(length) {
  return Number.parseFloat(length) || 0
}

function reducedMotion() {
  return window.matchMedia("(prefers-reduced-motion: reduce)").matches
}

class Scroller {
  constructor() {
    this.pos = 0
    this.vel = 0
    this.goal = null
    this.how = null
    this.frame = null
    this.last = 0
    this.wrote = null
    this.touching = false
    this.handAt = -Infinity
    this.waiting = null
    this.waitTimer = null

    window.addEventListener("wheel", () => this.hand(), { passive: true })
    // A finger is the hand once it drags: a tap scrolls nothing.
    window.addEventListener(
      "touchmove",
      () => {
        this.touching = true
        this.hand()
      },
      { passive: true }
    )
    const lifted = () => {
      if (!this.touching) return
      this.touching = false
      this.handAt = performance.now()
      this.wait()
    }
    window.addEventListener("touchend", lifted, { passive: true })
    window.addEventListener("touchcancel", lifted, { passive: true })
    // A key that scrolls, unless a page took it for its own use (the
    // prayer page moves a bead with Space and the arrows): known only once
    // every listener has run.
    window.addEventListener("keydown", (event) => {
      if (!SCROLL_KEYS.includes(event.key)) return
      const on = event.target instanceof Element ? event.target : null
      if (on?.closest(FIELDS)) return
      if ((event.key === " " || event.key === "Spacebar") && on?.closest(PRESSED_BY_SPACE)) return
      setTimeout(() => {
        if (!event.defaultPrevented) this.hand()
      }, 0)
    })
  }

  // The reader took the page.
  hand() {
    this.handAt = performance.now()
    this.halt()
    this.wait()
  }

  // A line that arrived while the page was the reader's is gone back to
  // when the hold runs out, if it is still on the page: a meditation's
  // next line can be half a minute away.
  wait() {
    clearTimeout(this.waitTimer)
    if (!this.waiting || this.touching) return
    const left = this.waiting.how.resumeAfter - (performance.now() - this.handAt)
    this.waitTimer = setTimeout(() => {
      const waiting = this.waiting
      if (!waiting) return
      if (this.yielding(waiting.how)) return this.wait()
      this.waiting = null
      if (waiting.element.isConnected) this.follow(waiting.element, waiting.how)
    }, Math.max(0, left) + 16)
  }

  // The voice stopped: a line that was waiting for the hold to run out is
  // let go, so a reader who scrolled back and paused is not pulled away.
  forget() {
    clearTimeout(this.waitTimer)
    this.waiting = null
  }

  // True while the page is the reader's: a finger on it, or `how.resumeAfter`
  // not yet past since their last move.
  yielding(how) {
    return this.touching || performance.now() - this.handAt < how.resumeAfter
  }

  // Keeps what the voice is on in view: left alone inside the band, else
  // brought to rest at `how.rest`. `what` is an element, or a place given
  // in pixels below the top of the view (where in a tall block the voice
  // has reached). While the page is the reader's an element waits (see
  // `wait`); a place does not, since it is stale by then and its caller
  // asks again as the voice moves.
  follow(what, how = FOLLOW.words) {
    if (!what && what !== 0) return
    this.waiting = null
    if (this.yielding(how)) {
      if (typeof what === "number") return
      this.waiting = { element: what, how }
      return this.wait()
    }
    const target = followTarget(
      {
        top: typeof what === "number" ? what : what.getBoundingClientRect().top,
        view: window.innerHeight,
        scrollTop: window.scrollY,
        goal: this.goal,
        room: this.room()
      },
      how
    )
    if (target !== null) this.travel(target, how)
  }

  // Travels to a place: "top", a number of pixels, or an element (which
  // comes to rest at `how.rest`).
  goTo(place, how = GO_TO.section) {
    this.waiting = null
    this.travel(this.resolve(place, how.rest), how)
  }

  // Is there, with no travel.
  jump(place, rest = 0) {
    this.waiting = null
    this.halt()
    this.write(this.resolve(place, rest))
  }

  // An element comes to rest `rest` of the view down; at 0 it sits where
  // the browser would put it, clear of what the page keeps at its top
  // (its own scroll-margin-top and the page's scroll-padding-top).
  resolve(place, rest) {
    if (place === "top") return 0
    if (typeof place === "number") return clamp(place, 0, this.room())
    const clear =
      rest > 0
        ? rest * window.innerHeight
        : px(getComputedStyle(place).scrollMarginTop) +
          px(getComputedStyle(document.documentElement).scrollPaddingTop)
    return clamp(window.scrollY + place.getBoundingClientRect().top - clear, 0, this.room())
  }

  room() {
    return document.documentElement.scrollHeight - window.innerHeight
  }

  travel(target, how) {
    const from = window.scrollY
    const far = Math.abs(target - from) > how.snapBeyond * window.innerHeight
    if (reducedMotion() || document.hidden || far) {
      this.halt()
      this.write(target)
      return
    }
    this.goal = target
    this.how = how
    if (this.frame !== null) return
    this.pos = from
    this.vel = 0
    this.wrote = from
    this.last = performance.now()
    this.frame = requestAnimationFrame((now) => this.tick(now))
  }

  tick(now) {
    this.frame = null
    if (this.goal === null) return
    // Somebody else moved the page (a scrollbar dragged, a find-in-page):
    // it is theirs. A page that grew shorter under the travel is not that.
    const at = window.scrollY
    const room = this.room()
    if (Math.abs(at - this.wrote) > 2 && at < room - 1) return this.hand()

    const goal = clamp(this.goal, 0, room)
    const dt = Math.min(Math.max(0, (now - this.last) / 1000), LONGEST_FRAME)
    this.last = now
    const next = springStep(this.pos, this.vel, goal, dt, this.how.response)
    this.pos = clamp(next.pos, 0, room)
    this.vel = next.vel

    // Within a pixel, it is there: the last of a spring's tail is too slow
    // to see and would land as one late step.
    if (Math.abs(this.pos - goal) < 1) {
      this.halt()
      this.write(goal)
      return
    }
    this.write(this.pos)
    this.frame = requestAnimationFrame((later) => this.tick(later))
  }

  write(top) {
    window.scrollTo({ top, behavior: "instant" })
    this.wrote = window.scrollY
  }

  halt() {
    if (this.frame !== null) cancelAnimationFrame(this.frame)
    this.frame = null
    this.goal = null
    this.vel = 0
  }
}

let page = null

// The page's scroller: one for the window, made when first asked for.
export function pageScroll() {
  if (!page) page = new Scroller()
  return page
}
