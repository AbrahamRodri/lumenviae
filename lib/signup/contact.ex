defmodule Signup.Contact do
  @moduledoc """
  A person, across every event: one row per email address, unique without
  regard to case. Registrations point at a contact, so the same person at
  five events is one contact.

  Joining the general mailing list is its own unchecked box on every form.
  A yes is kept as `marketing_opt_in_at` with where it was given
  (`opt_in_source`); leaving is `unsubscribed_at`, never a delete. Any
  marketing email sent later needs a working unsubscribe link and a postal
  address (CAN-SPAM).

  A walk-up may have no email at all; Postgres lets any number of rows
  share a null in the unique index, so each of those is its own contact.

  Contacts are written only by the registration actions
  (`Signup.Registration.Changes.AttachContact`), never by a page directly.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: Signup,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "contacts"
    schema "signup"
    repo Signup.Host.repo()
  end

  actions do
    defaults [:read]

    create :upsert do
      accept [:email, :first_name, :last_name, :phone, :source]
      upsert? true
      upsert_identity :unique_email
      # A returning person keeps where they first came from, and their
      # mailing-list answer is changed only by :opt_in below.
      upsert_fields [:first_name, :last_name, :phone, :updated_at]
    end

    update :opt_in do
      argument :source, :string

      change set_attribute(:marketing_opt_in_at, &DateTime.utc_now/0)
      change set_attribute(:opt_in_source, arg(:source))
      change set_attribute(:unsubscribed_at, nil)
    end
  end

  policies do
    # Only reached through the registration actions, which run as whoever
    # registered: the public on the event page, an organizer at a walk-up.
    policy action([:upsert, :opt_in]) do
      authorize_if always()
    end

    # The public sees a contact only through its own ticket (the name on it).
    policy action_type(:read) do
      authorize_if accessing_from(Signup.Registration, :contact)
      authorize_if Signup.Checks.Organizer
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :email, :ci_string, public?: true
    attribute :first_name, :string, allow_nil?: false, public?: true
    attribute :last_name, :string, allow_nil?: false, public?: true
    attribute :phone, :string, public?: true
    attribute :source, :string, public?: true

    attribute :marketing_opt_in_at, :utc_datetime_usec, public?: true
    attribute :opt_in_source, :string, public?: true
    attribute :unsubscribed_at, :utc_datetime_usec, public?: true

    timestamps()
  end

  relationships do
    has_many :registrations, Signup.Registration
  end

  calculations do
    calculate :name, :string, expr(first_name <> " " <> last_name)

    calculate :on_mailing_list?,
              :boolean,
              expr(not is_nil(marketing_opt_in_at) and is_nil(unsubscribed_at))
  end

  identities do
    identity :unique_email, [:email], nils_distinct?: true
  end
end
