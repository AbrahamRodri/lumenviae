# Signup: event registration

A small, reusable registration module, a stripped-down Zeffy: an event page
with a hard cap, a spot held before any money moves, payment by cash or
Venmo marked paid by an organizer, a QR ticket, check-in, walk-ups, a CSV
and a printable flyer. The first event is the Unveiled retreat
(`unveiled-2027`, Saturday March 20, 2027, capped at 60).

## Walled off

Written as if it were already its own app, so it can move out later:

- `lib/signup/` is the `Signup` Ash domain (`Contact`, `Event`,
  `Registration`), and `lib/signup_web/` its pages, with their own layout,
  components and plain CSS (`lib/signup_web/styles.css`, inlined).
- All its tables are in the Postgres schema `signup`; `pg_dump -n signup`
  takes everything.
- Not in GraphQL, the v2 JSON:API or the MCP server.
- Three seams, each one module: the Repo (`Signup.Host`), the organizer
  login and endpoint (`SignupWeb.Host`) and the router mount
  (`SignupWeb.Router`, two macro calls in `LumenViaeWeb.Router`). Plus the
  `ash_domains` entry and the shared `app.js` LiveView bundle.
- `test/signup/wall_test.exs` fails the build if Signup names a Lumen Viae
  module outside its seams, if anything outside `lib/signup/` names a Signup
  resource, or if Signup touches the Repo.

## Pages

Public:

- `/e/:slug` - the event page; `?src=flyer` is kept as the source.
- `/e/:slug/register?qty=N` - checkout, or the waitlist form once full.
- `/t/:token` - the ticket: how to pay while held, the QR once paid.
- `/retreat` - redirects to the featured event
  (`config :lumen_viae, Signup, featured_slug:`).

Organizers (the console's admin login), under `/organize`:

- `/organize` - events; `/organize/new`, `/organize/:slug/edit`.
- `/organize/:slug` - registrations, numbers, open and close registration.
- `/organize/:slug/r/:id` - one person: Paid: Venmo, Paid: Cash, comp,
  undo, move up from the waitlist, check in, cancel.
- `/organize/:slug/walk-up`, `/organize/:slug/check-in`,
  `/organize/:slug/check-in/:token` (what a ticket's QR opens),
  `/organize/:slug/flyer`, `/organize/:slug/export.csv`.

## The rules

- Spots taken = tickets on `held` + `paid` registrations. The registration
  that would pass the cap is `waitlisted` and is shown no way to pay, so
  nobody pays past the cap and nothing is refunded.
- The check runs inside the action's transaction with the event row
  locked (`SELECT ... FOR UPDATE`, `Registration.Changes.TakeSpot`). 120
  parallel registrations for 60 spots gave exactly 60 held.
- Checkout names the ways to pay but not who to pay: the Venmo handle and
  the amount appear on the ticket page only once the spot is held.
- An organizer's buttons (paid, undo, cancel, move up, check in) reread
  the registration with its row locked before acting
  (`Registration.Changes.Still`), so a page left open cannot mark paid a
  spot someone else cancelled and gave away.
- A comp counts as paid but adds nothing to Collected.
- An event cannot open without a price, without a way to pay when the
  price is above nothing, or without a Venmo handle when Venmo is offered.
- Answers to the event's questions are kept as text, at most 500
  characters each. The CSV export neutralises any cell a spreadsheet could
  run as a formula.
- The pages self-host their fonts (Inter in `priv/static/fonts/signup/`,
  Cinzel from the site's own), so no visitor's address goes to a font
  service. What registration collects is in the privacy policy's
  "Registering for an Event"; change it with anything that widens that.
- One email per event. Contacts are one row per email across events; the
  mailing-list box is unticked by default, a yes is kept with where it was
  given, and an unticked box never removes an earlier yes.
- Ticket links use a long random token; the short code (`UNV-4F7K`) is for
  the Venmo note and for people.
- No email is sent yet: the ticket page is the record, and says to save it.
- `hold_days` is stored but nothing releases unpaid holds yet.

## Running it

Create the Unveiled event as a draft on the live node, then fill in the
price and Venmo details on `/organize/unveiled-2027/edit` and press Open
registration:

    bin/lumen_viae rpc "Signup.Release.create_unveiled()"
