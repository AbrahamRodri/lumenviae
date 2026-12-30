// The maths of the site's one scroll (scroll.js). Not part of the bundle.
// Run it with: node --test assets/js/scroll.test.mjs
import assert from "node:assert/strict"
import { test } from "node:test"
import { FOLLOW, followTarget, placeRead, springStep } from "./scroll.js"

test("the spring arrives without passing its target", () => {
  let state = { pos: 0, vel: 0 }
  let furthest = 0
  for (let frame = 0; frame < 120; frame++) {
    state = springStep(state.pos, state.vel, 400, 1 / 60, FOLLOW.words.response)
    furthest = Math.max(furthest, state.pos)
  }
  assert.ok(furthest <= 400.0001)
  assert.ok(Math.abs(state.pos - 400) < 0.5)
})

test("one long frame lands where many short ones do", () => {
  let fine = { pos: 0, vel: 0 }
  for (let frame = 0; frame < 30; frame++) fine = springStep(fine.pos, fine.vel, 400, 0.01, 0.45)
  const coarse = springStep(0, 0, 400, 0.3, 0.45)
  assert.ok(Math.abs(fine.pos - coarse.pos) < 0.01)
  assert.ok(Math.abs(fine.vel - coarse.vel) < 0.01)
})

test("a new target mid-move keeps the speed", () => {
  const moving = springStep(0, 0, 400, 0.1, 0.45)
  const bent = springStep(moving.pos, moving.vel, 600, 0.001, 0.45)
  assert.ok(Math.abs(bent.vel - moving.vel) < moving.vel * 0.05)
})

test("a line inside the band leaves the page alone", () => {
  const page = { view: 800, scrollTop: 100, goal: null, room: 2000 }
  assert.equal(followTarget({ ...page, top: 300 }, FOLLOW.words), null)
})

test("a line below the band is brought to its rest", () => {
  const page = { view: 800, scrollTop: 100, goal: null, room: 2000 }
  assert.equal(followTarget({ ...page, top: 600 }, FOLLOW.words), 100 + 600 - 240)
})

test("a line the page is already travelling to is not asked for twice", () => {
  const page = { view: 800, scrollTop: 100, goal: 460, room: 2000 }
  assert.equal(followTarget({ ...page, top: 600 }, FOLLOW.words), null)
})

test("the foot of the page holds the target", () => {
  const page = { view: 800, scrollTop: 100, goal: null, room: 150 }
  assert.equal(followTarget({ ...page, top: 600 }, FOLLOW.words), 150)
})

test("a tall sentence is followed down as its time passes", () => {
  const tall = { top: 200, height: 900, view: 800, start: 10, end: 40 }
  assert.equal(placeRead({ ...tall, time: 10 }, FOLLOW.reading), 200)
  assert.equal(placeRead({ ...tall, time: 25 }, FOLLOW.reading), 650)
  assert.equal(placeRead({ ...tall, time: 99 }, FOLLOW.reading), 1100)
})

test("a short line is followed by its top alone", () => {
  const short = { top: 200, height: 60, view: 800, start: 10, end: 14, time: 12 }
  assert.equal(placeRead(short, FOLLOW.words), null)
})
