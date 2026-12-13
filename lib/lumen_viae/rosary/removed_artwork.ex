defmodule LumenViae.Rosary.RemovedArtwork do
  @moduledoc """
  A painting taken down in the console's Images screen, kept so it can be
  put back.

  Removing a painting (`:remove`) clears the record's key and measurements
  through its `:remove_artwork` action and writes them here, in one
  transaction. The credit (alt text, title, artist, licence, focal point)
  stays on the record, and the objects stay in S3, so restoring
  (`:restore`) writes the same key back through `:record_artwork` and
  deletes this row: the record shows exactly what it showed before.

  Nothing is deleted from S3 here. A record without a painting is served
  with none, and every client falls back: a set to its author's portrait
  or its mysteries' painting, anything else to the painting the app
  carries.

  Reach removed paintings through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  alias LumenViae.Rosary.{Author, CategoryCard, MeditationSet, Mystery, Painting}

  # The records that carry `LumenViae.Rosary.Artwork.Fragment`, by the
  # name a removal stores them under.
  @kinds %{
    "meditation_set" => MeditationSet,
    "author" => Author,
    "mystery" => Mystery,
    "category_card" => CategoryCard,
    "painting" => Painting
  }

  @doc "The kinds of record a painting can be removed from."
  def kinds, do: Map.keys(@kinds)

  @doc "The resource a kind names."
  def resource_for(kind), do: Map.fetch!(@kinds, kind)

  postgres do
    table "removed_artworks"
    repo LumenViae.Repo

    migration_types kind: :string,
                    label: :string,
                    image_key: :string,
                    removed_by: :string
  end

  actions do
    defaults [:read]

    read :newest_first do
      description "Every painting taken down and not yet put back, the latest first."
      prepare build(sort: [inserted_at: :desc, id: :desc])
    end

    create :remove do
      description "Takes a record's painting down and keeps what it showed, so it can be put back."
      accept []

      argument :kind, :string, allow_nil?: false

      argument :record_id, :integer do
        allow_nil? false
      end

      validate one_of(:kind, Map.keys(@kinds)), message: "is not a kind of record with a painting"

      change LumenViae.Rosary.RemovedArtwork.TakeDown
    end

    destroy :restore do
      description "Puts the painting back on its record and forgets the removal."
      require_atomic? false
      change LumenViae.Rosary.RemovedArtwork.PutBack
    end
  end

  # The console's alone: the public never learns what was taken down.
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

    # The record's name when it was taken down, so the list still says
    # what it was if the record is renamed or deleted since.
    attribute :label, :string do
      allow_nil? false
      constraints max_length: 255
    end

    attribute :image_key, :string do
      allow_nil? false
      constraints max_length: 255
    end

    attribute :image_width, :integer
    attribute :image_height, :integer
    attribute :image_updated_at, :utc_datetime

    attribute :image_variant_widths, {:array, :integer} do
      allow_nil? false
      default []
    end

    # The admin's email, or nil from an operator's shell.
    attribute :removed_by, :string do
      constraints max_length: 255
    end

    create_timestamp :inserted_at, type: :utc_datetime
  end
end
