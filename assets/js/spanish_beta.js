// The Spanish beta strip and notice (LumenViaeWeb.Components.SpanishBeta),
// as the iPhone app shows them. The root layout draws both, hidden, on a
// Spanish page only; this shows them:
// - the strip while the page is in Spanish, unless it was closed today
//   (its X keeps the day, so it comes back the next calendar day);
// - the notice the first time, however it is closed (Got it, Escape),
//   and on a tap of the strip.
// What is kept stays in this browser's storage, and the page works
// without it (private windows, blocked storage).

const CLOSED_ON = "spanishBeta.stripClosedOn"
const SHEET_SEEN = "spanishBeta.sheetSeen"

const read = key => {
  try { return window.localStorage.getItem(key) } catch (_e) { return null }
}

const write = (key, value) => {
  try { window.localStorage.setItem(key, value) } catch (_e) { /* not kept */ }
}

// Today in the visitor's own calendar, yyyy-mm-dd
const today = () => {
  const d = new Date()
  const pad = n => String(n).padStart(2, "0")
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
}

export function initSpanishBeta() {
  const strip = document.getElementById("es-beta-strip")
  const notice = document.getElementById("es-beta-notice")
  if (!strip || !notice) return

  const inSpanish = () => document.documentElement.lang === "es"

  const openNotice = () => {
    if (!notice.open && typeof notice.showModal === "function") notice.showModal()
  }

  // Seen however it leaves, so it never comes straight back
  notice.addEventListener("close", () => write(SHEET_SEEN, "1"))

  strip.querySelector("[data-role=es-beta-open]").addEventListener("click", openNotice)
  strip.querySelector("[data-role=es-beta-close]").addEventListener("click", () => {
    write(CLOSED_ON, today())
    strip.hidden = true
  })

  const refresh = () => {
    strip.hidden = !(inSpanish() && read(CLOSED_ON) !== today())
    if (!inSpanish() && notice.open) notice.close()
    if (inSpanish() && read(SHEET_SEEN) !== "1") openNotice()
  }

  // After app.js has set <html lang> for the page a live navigation
  // reached (an English page hides the strip, back to Spanish shows it).
  // This starts before that listener is added, so wait a tick for it.
  window.addEventListener("phx:page-loading-stop", () => setTimeout(refresh, 0))
  refresh()
}
