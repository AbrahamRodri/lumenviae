defmodule Signup do
  @moduledoc """
  Event registration: a small, reusable, stripped-down Zeffy. An event page
  with a hard cap, a spot held before any money moves, payment by cash or
  Venmo marked paid by an organizer, a QR ticket, check-in, walk-ups and a
  printable flyer. The first event is the Unveiled retreat.

  ## Walled off from Lumen Viae

  The module is written as if it were already its own app, so it can be
  lifted out later:

    * Its own namespaces, `Signup` here and `SignupWeb` for the pages, in
      `lib/signup/` and `lib/signup_web/`. Nothing in either names a Lumen
      Viae module outside `Signup.Host` and `SignupWeb.Host`.
    * Its own Postgres schema, `signup`, so `pg_dump -n signup` takes all of
      its data.
    * Its own layout and CSS.
    * Not in the GraphQL API, the v2 JSON:API or the MCP server.

  It touches Lumen Viae in three places, each behind one module: the Repo
  (`Signup.Host.repo/0`), the organizer login (`SignupWeb.Host`) and the
  router mount (`SignupWeb.Router`). Moving it to its own Phoenix app means
  copying the two folders, swapping those three and restoring the dump.

  ## The domain's only public entry point

  As `LumenViae.Rosary` is for the Rosary: pages call the functions below,
  never Ash on a resource. Reads are bang-only; writes return `{:ok, record}`
  or `{:error, error}`. Every `define` also has a `form_to_*` function
  (AshPhoenix), which the pages use for their forms.

  ## Who may do what

  The public may read an open or closed event, register for it and read a
  ticket by its token. Everything else needs an organizer: any signed-in
  actor (`Signup.Checks.Organizer`).
  """
  use Ash.Domain, otp_app: :lumen_viae, extensions: [AshPhoenix]

  resources do
    resource Signup.Contact

    resource Signup.Event do
      define :list_events, action: :read
      define :get_event, action: :read, get_by: [:id]
      define :get_event_by_slug, action: :by_slug, args: [:slug], get?: true
      define :get_public_event, action: :public_by_slug, args: [:slug], get?: true
      define :create_event, action: :create
      define :update_event, action: :update
      define :set_event_status, action: :set_status, args: [:status]
    end

    resource Signup.Registration do
      define :register, action: :register
      define :walk_up, action: :walk_up
      define :get_ticket, action: :by_token, args: [:token], get?: true
      define :list_registrations, action: :for_event, args: [:event_id]
      define :get_registration, action: :read, get_by: [:id]
      define :mark_paid, action: :mark_paid, args: [:payment_method]
      define :mark_unpaid, action: :mark_unpaid
      define :cancel_registration, action: :cancel
      define :promote_registration, action: :promote
      define :check_in, action: :check_in
      define :undo_check_in, action: :undo_check_in
    end
  end
end
