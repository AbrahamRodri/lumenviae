// The website's analytics tags (LumenViaeWeb.Components.SiteTags).
//
// Cloudflare's sets no cookie and loads at once. Google Analytics 4 and
// Microsoft Clarity set cookies, so they load after Accept, and only then:
// no answer, or Decline, and nothing is asked of either company.
//
// None of them loads in a browser that says it is being driven by a program
// (navigator.webdriver). The server leaves crawlers and tests out itself.
//
// The answer is kept in this browser's storage, never in a cookie. The
// banner stands in the public root layout, outside every LiveView, so the
// console and the Advent pages have none and this does nothing there.

const CHOICE = "lv:analytics-consent"

const CONSENT_DENIED = {
  ad_storage: "denied",
  ad_user_data: "denied",
  ad_personalization: "denied",
  analytics_storage: "denied",
}

let el = null
// The answer when storage is refused: it then lasts until the next load
let answered = null
let loaded = false
// The last page counted, for the next one's referrer
let lastPage = null
// The LiveView now open. A link inside the site, or Back, puts another
// element in its place; a bead, a filter and a reconnect keep it.
let openView = null

const currentView = () => document.querySelector("[data-phx-main]")
// What to give focus back to when the banner was opened by hand
let opener = null

function readChoice() {
  let kept = null
  try { kept = window.localStorage.getItem(CHOICE) } catch (_e) { /* storage refused */ }
  return kept === "granted" || kept === "denied" ? kept : answered
}

function keepChoice(choice) {
  answered = choice
  try { window.localStorage.setItem(CHOICE, choice) } catch (_e) { /* not kept */ }
}

// An address with only its campaign tags: a search typed on the site, or
// the bead a prayer has reached, is not Google's business.
function plainAddress(href) {
  let url
  try { url = new URL(href) } catch (_e) { return "" }
  const tags = [...url.searchParams].filter(([name]) => name.startsWith("utm_"))
  const query = new URLSearchParams(tags).toString()
  return url.origin + url.pathname + (query ? `?${query}` : "")
}

// Where the visitor came from. The console and the Advent pages carry no
// tag, and their addresses are not told to Google either.
function cameFrom() {
  const from = plainAddress(document.referrer)
  const path = from.startsWith(location.origin) ? new URL(from).pathname : ""
  return /^\/(admin|advent)(\/|$)/.test(path) ? "" : from
}

function loadScript(src) {
  const script = document.createElement("script")
  script.async = true
  script.src = src
  document.head.appendChild(script)
}

function loadGoogle(id) {
  window.dataLayer = window.dataLayer || []
  // gtag.js reads the arguments object itself, so this cannot be an arrow
  window.gtag = function () { window.dataLayer.push(arguments) }
  window.gtag("consent", "default", CONSENT_DENIED)
  window.gtag("consent", "update", { analytics_storage: "granted" })
  // These must come before "js". Given to "config", Google's script ignored
  // them: it sent a page_view of its own, with the raw address.
  window.gtag("set", {
    send_page_view: false,
    allow_google_signals: false,
    allow_ad_personalization_signals: false,
    page_location: plainAddress(location.href),
    page_referrer: cameFrom(),
  })
  window.gtag("js", new Date())
  window.gtag("config", id)
  loadScript(`https://www.googletagmanager.com/gtag/js?id=${encodeURIComponent(id)}`)
}

function loadClarity(id) {
  window.clarity = window.clarity || function () {
    (window.clarity.q = window.clarity.q || []).push(arguments)
  }
  window.clarity("consentv2", { ad_Storage: "denied", analytics_Storage: "granted" })
  loadScript(`https://www.clarity.ms/tag/${encodeURIComponent(id)}`)
}

// One page_view for the page now open
function countPage() {
  if (!loaded || !el.dataset.gaId) return
  const page = {
    page_title: document.title,
    page_location: plainAddress(location.href),
    page_referrer: lastPage || cameFrom(),
  }
  lastPage = page.page_location
  window.gtag("set", page)
  window.gtag("event", "page_view", page)
}

function start() {
  if (loaded) return
  loaded = true
  if (el.dataset.gaId) loadGoogle(el.dataset.gaId)
  if (el.dataset.clarityId) loadClarity(el.dataset.clarityId)
  countPage()
}

// Both companies set their cookies on the widest domain they can, so each
// parent of this host is tried.
function clearCookies() {
  const names = document.cookie
    .split("; ")
    .map(pair => pair.split("=")[0])
    .filter(name => /^(_ga(_.*)?|_clck|_clsk)$/.test(name))
  const labels = location.hostname.split(".")
  const domains = labels.map((_label, i) => `; domain=${labels.slice(i).join(".")}`)
  for (const name of names) {
    for (const domain of ["", ...domains]) {
      document.cookie = `${name}=; path=/; max-age=0${domain}`
    }
  }
}

// A script that has run cannot be taken out of a page, so the page starts
// again without them; what they leave as it closes is cleared on the way in.
function stop() {
  if (loaded) {
    window.gtag?.("consent", "update", CONSENT_DENIED)
    window.clarity?.("consentv2", { ad_Storage: "denied", analytics_Storage: "denied" })
    if (el.dataset.gaId) window[`ga-disable-${el.dataset.gaId}`] = true
    clearCookies()
    location.reload()
    return
  }
  clearCookies()
}

function apply(choice) {
  if (choice === "granted") start()
  else stop()
}

// It waits out a page with a prayer under way or a player of its own, the
// pages the chant player stands aside for, unless it was asked for there.
function paint() {
  const waiting = !!document.querySelector("[data-hides-chant-player]")
  const shows = opener !== null || (readChoice() === null && !waiting)
  if (shows) {
    const line = el.querySelector("[data-role=consent-choice]")
    const choice = readChoice()
    line.hidden = choice === null
    line.textContent = `Your answer now: ${choice === "granted" ? "Accept" : "Decline"}.`
  }
  el.hidden = !shows
  document.documentElement.toggleAttribute("data-site-consent", shows)
}

function pageOpened() {
  const view = currentView()
  if (view === openView) return
  openView = view
  opener = null
  paint()
  countPage()
}

function openSettings(button) {
  opener = button
  paint()
  el.querySelector("#site-consent-title").focus()
}

function answer(choice) {
  const before = readChoice()
  const back = opener || document.getElementById("main-content")
  keepChoice(choice)
  opener = null
  paint()
  back?.focus({ preventScroll: true })
  if (choice !== before) apply(choice)
}

// "spa": false has it count full loads only. It would otherwise count every
// change of address, and the prayer page changes its own at each bead.
function loadCloudflare() {
  const token = document.querySelector("meta[name=cloudflare-beacon]")?.content
  if (!token) return
  const script = document.createElement("script")
  script.defer = true
  script.src = "https://static.cloudflareinsights.com/beacon.min.js"
  script.dataset.cfBeacon = JSON.stringify({ token, spa: false })
  document.head.appendChild(script)
}

export function initSiteTags() {
  if (navigator.webdriver) return
  loadCloudflare()

  el = document.getElementById("site-consent")
  if (!el) return

  el.addEventListener("click", event => {
    const button = event.target.closest("[data-consent]")
    if (button) answer(button.dataset.consent)
  })
  document.addEventListener("click", event => {
    const button = event.target.closest("[data-role=cookie-settings]")
    if (button) openSettings(button)
  })

  // The page's foot keeps as much room as the banner takes
  new ResizeObserver(() => {
    document.documentElement.style.setProperty("--site-consent-height", `${el.offsetHeight}px`)
  }).observe(el)

  openView = currentView()
  // A moment later, for the page's title is set after this event; a page
  // left again before then is not counted.
  let settling = null
  window.addEventListener("phx:page-loading-stop", () => {
    clearTimeout(settling)
    settling = setTimeout(pageOpened, 100)
  })
  // A page that comes to stand aside, or stops, without a navigation
  new MutationObserver(paint).observe(document.body, {
    subtree: true,
    attributes: true,
    attributeFilter: ["data-hides-chant-player"],
  })
  // Answered in another tab
  window.addEventListener("storage", event => {
    if (event.key !== CHOICE) return
    paint()
    if (readChoice()) apply(readChoice())
  })

  paint()
  apply(readChoice())
}
