defmodule LumenViae.Rosary.Painting do
  @moduledoc """
  A painting of the apps' library, by the name the apps know it under.

  The name (`joyful_annunciation`, `topic_confession`, `hour_morning`) is
  the key an app asks for a painting by, and is also the name of the copy
  the iOS app carries. It never changes once given: a new picture for the
  same subject is a new upload on the same row, and every place that asks
  for the name shows it.

  The picture, its focal point and its credit are the artwork columns of
  `LumenViae.Rosary.Artwork.Fragment`. What shows it is
  `LumenViae.Rosary.PaintingAssignment`. Both are served as one document,
  `LumenViae.Rosary.PaintingLibrary`, and only once published (alt text
  and a licence).

  Reach paintings through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshPaperTrail.Resource],
    fragments: [LumenViae.Rosary.Artwork.Fragment]

  alias LumenViae.Rosary.Artwork

  postgres do
    table "paintings"
    repo LumenViae.Repo

    migration_types name: :string,
                    image_key: :string,
                    image_width: :integer,
                    image_height: :integer,
                    image_title: :string,
                    image_artist: :string,
                    image_year: :string,
                    image_source_url: :string,
                    image_license: :string

    check_constraints do
      check_constraint :image_focal_x, "image_focal_x_in_range",
        check: "image_focal_x >= 0.0 AND image_focal_x <= 1.0",
        message: "must be between 0.0 and 1.0"

      check_constraint :image_focal_y, "image_focal_y_in_range",
        check: "image_focal_y >= 0.0 AND image_focal_y <= 1.0",
        message: "must be between 0.0 and 1.0"
    end
  end

  # As on LumenViae.Rosary.Mystery, which says why for each option.
  paper_trail do
    change_tracking_mode :snapshot
    store_action_name? true
    ignore_attributes [:inserted_at, :updated_at]
    ignore_actions [:record_artwork_variants]
    reference_source? false

    belongs_to_actor :admin, LumenViae.Accounts.Admin,
      domain: LumenViae.Accounts,
      on_delete: :nilify

    version_extensions authorizers: [Ash.Policy.Authorizer]
    mixin LumenViae.Rosary.VersionPolicies
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      primary? true
      description "Adds a painting to the library by name, its picture still to be uploaded."
      accept [:name | Artwork.editable_fields()]
    end

    # The name is not accepted: the apps ask for a painting by it.
    update :update do
      primary? true
      description "Changes a painting's description, credit and focal point."
      accept Artwork.editable_fields()

      # With the record in hand the paper trail can tell an edit from a save
      # that changed nothing, and writes no version for the latter.
      require_atomic? false
    end

    read :by_name do
      description "Every painting of the library, by name."
      prepare build(sort: [name: :asc])
    end
  end

  # As for every resource carrying artwork: the public may read, and the
  # API serves only what is published; writing is the console's.
  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end

    policy action_type(:read) do
      authorize_if always()
    end
  end

  validations do
    validate match(:name, ~r/\A[a-z][a-z0-9_]*\z/),
      where: [changing(:name)],
      message: "must be lowercase letters, digits and underscores, starting with a letter"
  end

  attributes do
    integer_primary_key :id

    attribute :name, :string do
      allow_nil? false
      public? true
      constraints max_length: 80
      description "The key the apps ask for the painting by: joyful_annunciation."
    end

    create_timestamp :inserted_at, type: :utc_datetime
    update_timestamp :updated_at, type: :utc_datetime
  end

  relationships do
    has_many :assignments, LumenViae.Rosary.PaintingAssignment do
      source_attribute :name
      destination_attribute :painting_name
      public? true
      sort subject: :asc
    end
  end

  calculations do
    calculate :artwork, LumenViae.Rosary.Types.Artwork, LumenViae.Rosary.Artwork.Published do
      public? true

      description "The painting. Null until it is uploaded and published with alt text and a licence."
    end
  end

  identities do
    identity :unique_name, [:name]
  end
end
