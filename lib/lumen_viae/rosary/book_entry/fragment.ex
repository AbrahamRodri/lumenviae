defmodule LumenViae.Rosary.BookEntry.Fragment do
  @moduledoc """
  What every entry of the Prayer Book shares, whether a prayer, a topic
  (a chapter), an order of prayer, a song to Mary or a novena: its key, its
  place in the list, its history, who may do what, and the check each write
  must pass (`LumenViae.Rosary.BookEntry.KeepsTheBook`).

  `key` is the `id` the Prayer Book document serves (`sub_tuum`). Devices
  store it with saved prayers and a novena's progress, so it is given once
  and no action changes it. The row's own `id` never leaves the console.
  """
  use Spark.Dsl.Fragment,
    of: Ash.Resource,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshPaperTrail.Resource]

  # As on LumenViae.Rosary.Mystery, which says why for each option.
  paper_trail do
    change_tracking_mode :snapshot
    store_action_name? true
    ignore_attributes [:inserted_at, :updated_at]
    reference_source? false

    belongs_to_actor :admin, LumenViae.Accounts.Admin,
      domain: LumenViae.Accounts,
      on_delete: :nilify

    version_extensions authorizers: [Ash.Policy.Authorizer]
    mixin LumenViae.Rosary.VersionPolicies
  end

  actions do
    defaults [:read]

    read :in_order do
      description "Every one, in the book's order."
      prepare build(sort: [position: :asc, id: :asc])
    end

    destroy :destroy do
      primary? true
      description "Takes it out of the book. Refused while anything still names it."
      require_atomic? false
    end
  end

  # The book is public; writing it is the console's.
  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end

    policy action_type(:read) do
      authorize_if always()
    end
  end

  changes do
    change LumenViae.Rosary.BookEntry.LastPlace, on: [:create]
    change LumenViae.Rosary.BookEntry.KeepsTheBook, on: [:create, :update, :destroy]
  end

  validations do
    validate match(:key, ~r/\A[a-z][a-z0-9_]*\z/),
      where: [changing(:key)],
      message: "must be lowercase letters, digits and underscores, starting with a letter"
  end

  attributes do
    integer_primary_key :id

    attribute :key, :string do
      allow_nil? false
      public? true
      constraints max_length: 80

      description "The id the apps know it by (sub_tuum): lowercase words joined by underscores. Devices store it, so it can never be changed."
    end

    attribute :position, :integer do
      allow_nil? false
      public? true
      description "Its place in the list, lowest first. Left out of a new one, it goes last."
    end

    create_timestamp :inserted_at, type: :utc_datetime
    update_timestamp :updated_at, type: :utc_datetime
  end

  identities do
    identity :unique_key, [:key]
  end
end
