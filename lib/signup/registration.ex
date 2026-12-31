defmodule Signup.Registration do
  @moduledoc """
  One person's place at one event, for one or more tickets.

  ## Status

    * `held` - a spot is theirs and they have not paid. They see how to pay.
    * `paid` - an organizer marked it paid (`cash`, `venmo` or `comp`).
    * `waitlisted` - the event was full. They see no way to pay at all.
    * `cancelled` - an organizer cancelled it; the spot is free again.
    * `expired` - reserved for unpaid holds released after the event's
      `hold_days`; nothing sets it yet.

  Spots taken are the tickets on `held` and `paid` registrations. The
  registration that would take spot 61 is waitlisted, and the check runs
  with the event row locked, so two people can never both get spot 60
  (`Signup.Registration.Changes.TakeSpot`). Nobody is shown how to pay
  until they hold a spot, so nobody pays past the cap and nothing is ever
  refunded.

  ## Code and token

  `code` (`UNV-4F7K`) is short, for people: on the ticket, in the Venmo note,
  read aloud at check-in. `token` is long and random, for links: the ticket
  page is `/t/:token`, so a guessed code shows nobody's ticket.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: Signup,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  alias Signup.Registration.Changes

  postgres do
    table "registrations"
    schema "signup"
    repo Signup.Host.repo()

    references do
      reference :event, on_delete: :delete
      reference :contact, on_delete: :restrict
    end
  end

  actions do
    defaults [:read]

    # The public form on the event page.
    create :register do
      accept [:event_id, :quantity, :preferred_method, :answers]

      argument :first_name, :string, allow_nil?: false
      argument :last_name, :string, allow_nil?: false
      argument :email, :ci_string, allow_nil?: false
      argument :phone, :string
      argument :marketing_opt_in, :boolean, default: false
      argument :source, :string, default: "web"

      validate match(:email, ~r/^[^\s@]+@[^\s@]+\.[^\s@]+$/), message: "enter a valid email"

      change set_attribute(:source, arg(:source))
      change Changes.AttachContact
      change Changes.TakeSpot
      change Changes.AssignCode
    end

    # An organizer at the table: someone who is standing there, usually
    # paying cash on the spot. Never waitlisted: a full event says so.
    create :walk_up do
      accept [:event_id, :quantity, :answers]

      argument :first_name, :string, allow_nil?: false
      argument :last_name, :string, allow_nil?: false
      argument :email, :ci_string
      argument :phone, :string
      argument :marketing_opt_in, :boolean, default: false

      argument :payment_method, :atom, constraints: [one_of: [:cash, :venmo, :comp]]

      validate match(:email, ~r/^[^\s@]+@[^\s@]+\.[^\s@]+$/),
        message: "enter a valid email",
        where: [present(:email)]

      change set_attribute(:source, "walk-up")
      change Changes.AttachContact
      change {Changes.TakeSpot, waitlist?: false}
      change Changes.AssignCode
      change Changes.PayOnTheSpot
    end

    read :by_token do
      get? true
      argument :token, :string, allow_nil?: false
      filter expr(token == ^arg(:token))
      prepare build(load: [:contact, :event])
    end

    read :for_event do
      argument :event_id, :uuid, allow_nil?: false
      filter expr(event_id == ^arg(:event_id))
      prepare build(load: [:contact], sort: [inserted_at: :desc])
    end

    update :mark_paid do
      argument :payment_method, :atom,
        allow_nil?: false,
        constraints: [one_of: [:cash, :venmo, :comp]]

      require_atomic? false
      validate attribute_equals(:status, :held), message: "only a held spot can be marked paid"
      change {Changes.Still, status: [:held], message: "only a held spot can be marked paid"}

      change set_attribute(:status, :paid)
      change set_attribute(:payment_method, arg(:payment_method))
      change Changes.StampPayment
    end

    update :mark_unpaid do
      require_atomic? false
      validate attribute_equals(:status, :paid), message: "this registration is not paid"
      validate absent(:checked_in_at), message: "undo the check-in first"

      change {Changes.Still,
              status: [:paid],
              message: "this registration is not paid",
              checked_in: false,
              checked_in_message: "undo the check-in first"}

      change set_attribute(:status, :held)
      change set_attribute(:payment_method, nil)
      change set_attribute(:paid_at, nil)
      change set_attribute(:paid_by, nil)
    end

    update :cancel do
      require_atomic? false

      validate attribute_in(:status, [:held, :paid, :waitlisted]),
        message: "this registration is already cancelled"

      change {Changes.Still,
              status: [:held, :paid, :waitlisted],
              message: "this registration is already cancelled"}

      change set_attribute(:status, :cancelled)
      change set_attribute(:cancelled_at, &DateTime.utc_now/0)
    end

    # Off the waitlist into a held spot, if one is free.
    update :promote do
      require_atomic? false

      validate attribute_equals(:status, :waitlisted),
        message: "this registration is not waitlisted"

      change {Changes.Still,
              status: [:waitlisted], message: "this registration is not waitlisted"}

      change {Changes.TakeSpot, waitlist?: false}
    end

    update :check_in do
      require_atomic? false
      validate attribute_equals(:status, :paid), message: "mark it paid before checking in"
      validate absent(:checked_in_at), message: "already checked in"

      change {Changes.Still,
              status: [:paid],
              message: "mark it paid before checking in",
              checked_in: false,
              checked_in_message: "already checked in"}

      change set_attribute(:checked_in_at, &DateTime.utc_now/0)
    end

    update :undo_check_in do
      require_atomic? false
      change set_attribute(:checked_in_at, nil)
    end
  end

  policies do
    policy action([:register, :by_token]) do
      authorize_if always()
    end

    policy action([
             :read,
             :for_event,
             :walk_up,
             :mark_paid,
             :mark_unpaid,
             :cancel,
             :promote,
             :check_in,
             :undo_check_in
           ]) do
      authorize_if Signup.Checks.Organizer
    end
  end

  validations do
    validate compare(:quantity, greater_than: 0)
  end

  attributes do
    uuid_primary_key :id

    attribute :code, :string, allow_nil?: false, public?: true
    attribute :token, :string, allow_nil?: false, sensitive?: true, public?: true

    attribute :status, :atom,
      allow_nil?: false,
      default: :held,
      constraints: [one_of: [:held, :paid, :waitlisted, :cancelled, :expired]],
      public?: true

    attribute :quantity, :integer, allow_nil?: false, default: 1, public?: true
    # The price times the quantity, copied from the event when the spot is
    # taken, so a later price change never changes what someone owes.
    attribute :amount_cents, :integer, allow_nil?: false, default: 0, public?: true

    # How they said they would pay, on the form.
    attribute :preferred_method, :atom,
      constraints: [one_of: [:venmo, :cash]],
      public?: true

    # How they did pay, as the organizer marked it.
    attribute :payment_method, :atom,
      constraints: [one_of: [:cash, :venmo, :comp]],
      public?: true

    attribute :paid_at, :utc_datetime_usec, public?: true
    # Which organizer marked it paid, by their email.
    attribute :paid_by, :string, public?: true
    attribute :checked_in_at, :utc_datetime_usec, public?: true
    attribute :cancelled_at, :utc_datetime_usec, public?: true

    attribute :answers, :map, allow_nil?: false, default: %{}, public?: true
    # web, flyer or walk-up
    attribute :source, :string, allow_nil?: false, default: "web", public?: true

    timestamps()
  end

  relationships do
    belongs_to :event, Signup.Event, allow_nil?: false, public?: true
    belongs_to :contact, Signup.Contact, allow_nil?: false, public?: true
  end

  identities do
    identity :unique_code, [:code]
    identity :unique_token, [:token]

    identity :one_per_person, [:event_id, :contact_id],
      message: "this email is already registered for this event"
  end
end
