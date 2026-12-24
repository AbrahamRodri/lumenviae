defmodule LumenViae.Rosary.ArtworkToReplace do
  @moduledoc """
  A painting marked in the console's Images screen as one to find a better
  image for. The painting stays in use; the mark only says it should be
  replaced, so the marked ones can be listed and looked for.

  A mark is kept per record, with the key of the painting it was made on.
  It stands only while the record still shows that painting: once a new
  painting is uploaded, or the painting is taken down, the mark no longer
  shows anywhere (`LumenViae.Rosary.paintings_in_use/1`), so nobody has to
  clear it by hand. Restoring the same painting brings the mark back.

  Reach the marks through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  alias LumenViae.Rosary.RemovedArtwork

  postgres do
    table "artworks_to_replace"
    repo LumenViae.Repo

    migration_types kind: :string,
                    label: :string,
                    image_key: :string,
                    marked_by: :string
  end

  actions do
    defaults [:read]

    read :newest_first do
      description "Every mark made, the latest first, including ones whose painting has since changed."
      prepare build(sort: [inserted_at: :desc, id: :desc])
    end

    create :mark do
      description "Marks a record's painting as one to find a better image for. Marking it again replaces the mark."
      accept []
      upsert? true
      upsert_identity :one_per_record
      upsert_fields [:label, :image_key, :marked_by, :inserted_at]

      argument :kind, :string, allow_nil?: false
      argument :record_id, :integer, allow_nil?: false

      validate one_of(:kind, RemovedArtwork.kinds()),
        message: "is not a kind of record with a painting"

      change LumenViae.Rosary.ArtworkToReplace.Mark
    end

    destroy :unmark do
      description "Takes the mark off: the painting is good enough as it is."
      primary? true
    end
  end

  # The console's alone, as the removals are.
  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end
  end

  attributes do
    integer_primary_key :id

    attribute :kind, :string do
      allow_nil? false
      constraints max_length: 32
    end

    attribute :record_id, :integer, allow_nil?: false

    # The record's name when it was marked.
    attribute :label, :string do
      allow_nil? false
      constraints max_length: 255
    end

    # The painting the mark was made on; a different key means it has
    # been replaced since.
    attribute :image_key, :string do
      allow_nil? false
      constraints max_length: 255
    end

    # The admin's email, or nil from an operator's shell.
    attribute :marked_by, :string do
      constraints max_length: 255
    end

    create_timestamp :inserted_at, type: :utc_datetime, writable?: true
  end

  identities do
    identity :one_per_record, [:kind, :record_id]
  end
end
