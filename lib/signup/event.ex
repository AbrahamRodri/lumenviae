defmodule Signup.Event do
  @moduledoc """
  One event people register for: what, when, where, how many and how to pay.

  Times are the venue's wall clock (`starts_at`, `ends_at` are naive), with
  the venue's `timezone` kept beside them, so "9:00 AM" is always printed
  as it was entered. Timestamps that are moments (a registration, a
  check-in) are UTC and shown in this zone (`Signup.Clock`).

  ## Status

  `draft` (only organizers see it), `open` (taking registrations),
  `closed` (the page shows, the form does not) and `archived`. An event
  cannot open until it has a price, and a Venmo handle if Venmo is offered
  (`Signup.Event.ReadyToOpen`).

  ## Capacity

  Spots taken are the tickets on `held` and `paid` registrations
  (`spots_taken`); a waitlisted, cancelled or expired one holds none. The
  check that hands out the last spot runs with this row locked
  (`Signup.Registration.Changes.TakeSpot`).
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: Signup,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  @fields [
    :slug,
    :title,
    :kicker,
    :wordmark,
    :tagline,
    :description,
    :hosted_by,
    :starts_at,
    :ends_at,
    :timezone,
    :checkin_note,
    :venue,
    :address,
    :capacity,
    :max_per_order,
    :price_cents,
    :price_note,
    :ticket_label,
    :payment_methods,
    :venmo_handle,
    :venmo_name,
    :cash_instructions,
    :contact_name,
    :contact_phone,
    :code_prefix,
    :hold_days,
    :waitlist_enabled,
    :questions,
    :theme,
    :flyer_quote,
    :flyer_quote_ref,
    :mailing_list_label
  ]

  postgres do
    table "events"
    schema "signup"
    repo Signup.Host.repo()
    # The default lives in the resource; the column has none.
    migration_defaults payment_methods: "nil"
  end

  actions do
    defaults [:read]

    read :by_slug do
      get? true
      argument :slug, :string, allow_nil?: false
      filter expr(slug == ^arg(:slug))
    end

    # What the public may see: an event that is open, or closed but still
    # worth a page. Drafts and archived events are not found.
    read :public_by_slug do
      get? true
      argument :slug, :string, allow_nil?: false
      filter expr(slug == ^arg(:slug) and status in [:open, :closed])
    end

    create :create do
      primary? true
      accept @fields
    end

    update :update do
      primary? true
      accept @fields
      require_atomic? false
      validate Signup.Event.ReadyToOpen, where: [attribute_equals(:status, :open)]
    end

    update :set_status do
      argument :status, :atom,
        allow_nil?: false,
        constraints: [one_of: [:draft, :open, :closed, :archived]]

      require_atomic? false
      change set_attribute(:status, arg(:status))
      validate Signup.Event.ReadyToOpen, where: [argument_equals(:status, :open)]
    end
  end

  policies do
    policy action(:public_by_slug) do
      authorize_if always()
    end

    # The public reads an event through its own ticket, too.
    policy action(:read) do
      authorize_if accessing_from(Signup.Registration, :event)
      authorize_if Signup.Checks.Organizer
    end

    policy action([:by_slug, :create, :update, :set_status]) do
      authorize_if Signup.Checks.Organizer
    end
  end

  validations do
    validate match(:slug, ~r/^[a-z0-9]+(?:-[a-z0-9]+)*$/),
      message: "use lowercase letters, numbers and dashes"

    validate match(:code_prefix, ~r/^[A-Z0-9]{2,5}$/),
      message: "use 2 to 5 capital letters or numbers"

    validate compare(:capacity, greater_than: 0)
    validate compare(:max_per_order, greater_than: 0)
    validate compare(:ends_at, greater_than: :starts_at), where: [present([:starts_at, :ends_at])]
  end

  attributes do
    uuid_primary_key :id

    attribute :slug, :string, allow_nil?: false, public?: true
    attribute :title, :string, allow_nil?: false, public?: true
    # The small line above the title, such as "Sacred Heart Church, Fresno".
    attribute :kicker, :string, public?: true
    # The word on the banner and the flyer; the title in capitals if unset.
    attribute :wordmark, :string, public?: true
    attribute :tagline, :string, public?: true
    attribute :description, :string, public?: true
    attribute :hosted_by, :string, public?: true

    attribute :starts_at, :naive_datetime, allow_nil?: false, public?: true
    attribute :ends_at, :naive_datetime, public?: true
    attribute :timezone, :string, allow_nil?: false, default: "America/Los_Angeles", public?: true
    attribute :checkin_note, :string, public?: true

    attribute :venue, :string, public?: true
    attribute :address, :string, public?: true

    attribute :status, :atom,
      allow_nil?: false,
      default: :draft,
      constraints: [one_of: [:draft, :open, :closed, :archived]],
      public?: true

    attribute :capacity, :integer, allow_nil?: false, public?: true
    attribute :max_per_order, :integer, allow_nil?: false, default: 4, public?: true

    # Null until it is decided; the event cannot open without it. 0 is free.
    attribute :price_cents, :integer, public?: true, constraints: [min: 0]
    # Shown beside the price, such as "lunch included".
    attribute :price_note, :string, public?: true
    # What one ticket is called on the page and the order line.
    attribute :ticket_label, :string, allow_nil?: false, default: "Ticket", public?: true

    attribute :payment_methods, {:array, :atom},
      allow_nil?: false,
      default: [:venmo, :cash],
      constraints: [items: [one_of: [:venmo, :cash]]],
      public?: true

    attribute :venmo_handle, :string, public?: true
    # The name Venmo shows for the handle, so people know they found it.
    attribute :venmo_name, :string, public?: true
    attribute :cash_instructions, :string, public?: true

    attribute :contact_name, :string, public?: true
    attribute :contact_phone, :string, public?: true

    attribute :code_prefix, :string, allow_nil?: false, default: "REG", public?: true

    # Stored for later: release unpaid holds after this many days. Nothing
    # acts on it yet, so holds stay until an organizer cancels them.
    attribute :hold_days, :integer, public?: true
    attribute :waitlist_enabled, :boolean, allow_nil?: false, default: true, public?: true

    # Extra questions on the form: a list of %{"key", "label", "required"}.
    attribute :questions, {:array, :map}, allow_nil?: false, default: [], public?: true

    attribute :theme, :string, allow_nil?: false, default: "marian", public?: true

    attribute :flyer_quote, :string, public?: true
    attribute :flyer_quote_ref, :string, public?: true
    attribute :mailing_list_label, :string, public?: true

    timestamps()
  end

  relationships do
    has_many :registrations, Signup.Registration
  end

  calculations do
    calculate :spots_left, :integer, expr(capacity - spots_taken)
  end

  # Counted whoever is looking: the public page shows the spots left
  # without anyone being allowed to read the registrations themselves.
  aggregates do
    sum :spots_taken, :registrations, :quantity do
      authorize? false
      filter expr(status in [:held, :paid])
      default 0
    end

    sum :paid_spots, :registrations, :quantity do
      authorize? false
      filter expr(status == :paid)
      default 0
    end

    sum :held_spots, :registrations, :quantity do
      authorize? false
      filter expr(status == :held)
      default 0
    end

    sum :waitlist_spots, :registrations, :quantity do
      authorize? false
      filter expr(status == :waitlisted)
      default 0
    end

    count :waitlist_count, :registrations do
      authorize? false
      filter expr(status == :waitlisted)
    end

    sum :checked_in_spots, :registrations, :quantity do
      authorize? false
      filter expr(status == :paid and not is_nil(checked_in_at))
      default 0
    end

    sum :collected_cents, :registrations, :amount_cents do
      authorize? false
      filter expr(status == :paid and payment_method != :comp)
      default 0
    end

    sum :cash_spots, :registrations, :quantity do
      authorize? false
      filter expr(status == :paid and payment_method == :cash)
      default 0
    end

    sum :venmo_spots, :registrations, :quantity do
      authorize? false
      filter expr(status == :paid and payment_method == :venmo)
      default 0
    end
  end

  identities do
    identity :unique_slug, [:slug]
  end
end
