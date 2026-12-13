defmodule LumenViae.Rosary.PaintingAssignment do
  @moduledoc """
  Which painting of the library a thing in the apps is shown with: the
  prayer `prayer:memorare`, the topic `topic:penance`, the chant group
  `chant_group:mass`. One painting at most for each subject
  (`LumenViae.Rosary.PaintingSubjects` lists them); a subject with none
  keeps the painting the app carries for it.

  The same painting is framed differently in different places, so an
  assignment may carry its own focal point and caption. Without them the
  painting's own are used.

  Reach assignments through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshPaperTrail.Resource]

  alias LumenViae.Rosary.PaintingAssignment.KnownSubject

  @fields [:painting_name, :focal_x, :focal_y, :caption]

  postgres do
    table "painting_assignments"
    repo LumenViae.Repo

    migration_types subject: :string, painting_name: :string, caption: :string

    # A painting something is shown with cannot be deleted from under it.
    references do
      reference :painting, on_delete: :restrict, on_update: :update
    end

    custom_indexes do
      index [:painting_name]
    end

    check_constraints do
      check_constraint :focal_x, "focal_point_in_range",
        check:
          "(focal_x IS NULL AND focal_y IS NULL) OR (focal_x BETWEEN 0.0 AND 1.0 AND focal_y BETWEEN 0.0 AND 1.0)",
        message: "must be between 0.0 and 1.0, with focal_y"
    end
  end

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
    defaults [:read, :destroy]

    create :assign do
      primary? true

      description "Shows a subject with a painting, in place of any it had. A focal point or caption not given is the painting's own."

      accept [:subject | @fields]
      upsert? true
      upsert_identity :unique_subject
      upsert_fields @fields ++ [:updated_at]

      # An upsert writes only what the changeset holds, so what was not
      # given is set empty here, or the last painting's framing would stay.
      change set_new_attribute(:focal_x, nil)
      change set_new_attribute(:focal_y, nil)
      change set_new_attribute(:caption, nil)
    end

    update :update do
      primary? true
      accept @fields
      require_atomic? false
    end

    read :by_subject do
      description "Every assignment, by subject."
      prepare build(sort: [subject: :asc])
    end
  end

  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end

    policy action_type(:read) do
      authorize_if always()
    end
  end

  validations do
    validate KnownSubject, where: [changing(:subject)]

    validate present([:focal_x, :focal_y], exactly: 2),
      where: [present([:focal_x, :focal_y], at_least: 1)],
      message: "must be given together"

    validate numericality(:focal_x, greater_than_or_equal_to: 0.0, less_than_or_equal_to: 1.0),
      where: [changing(:focal_x)],
      message: "must be between 0.0 and 1.0"

    validate numericality(:focal_y, greater_than_or_equal_to: 0.0, less_than_or_equal_to: 1.0),
      where: [changing(:focal_y)],
      message: "must be between 0.0 and 1.0"
  end

  attributes do
    integer_primary_key :id

    attribute :subject, :string do
      allow_nil? false
      public? true
      constraints max_length: 120

      description "What is shown with the painting, as `<kind>:<id>`: prayer:memorare, topic:penance, mystery:joyful_1."
    end

    attribute :focal_x, :float do
      public? true

      description "Where the subject of the painting sits across the canvas in this place, 0 to 1. Null: the painting's own focal point."
    end

    attribute :focal_y, :float do
      public? true
      description "The same down the canvas, 0 to 1."
    end

    attribute :caption, :string do
      public? true
      constraints max_length: 255
      description "What the painting is called in this place. Null: its own title."
    end

    create_timestamp :inserted_at, type: :utc_datetime
    update_timestamp :updated_at, type: :utc_datetime
  end

  relationships do
    belongs_to :painting, LumenViae.Rosary.Painting do
      source_attribute :painting_name
      destination_attribute :name
      attribute_type :string
      attribute_public? true
      allow_nil? false
      public? true
    end
  end

  identities do
    identity :unique_subject, [:subject]
  end
end
