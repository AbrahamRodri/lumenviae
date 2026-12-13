defmodule LumenViae.Rosary.BookOrder do
  @moduledoc """
  An order of prayer: a few of the book's prayers said together, one after
  another (Morning Prayers, Before Mass). The words are the prayers'; an
  order only names them.

  Reach them through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    fragments: [LumenViae.Rosary.BookEntry.Fragment]

  alias LumenViae.Rosary.Types

  @fields [
    :title,
    :latin_title,
    :occasion,
    :detail,
    :chapter_id,
    :search_words,
    :prayer_ids,
    :in_eastertide,
    :closes_with_marian_antiphon
  ]

  postgres do
    table "book_orders"
    repo LumenViae.Repo
    migration_types key: :string, position: :integer
  end

  actions do
    create :create do
      primary? true
      description "Adds an order of prayer."
      accept [:key, :position | @fields]
      allow_nil_input [:position]
    end

    update :update do
      primary? true
      description "Changes an order of prayer. prayer_ids replaces the whole list."
      accept [:position | @fields]
      require_atomic? false
    end

    destroy :destroy do
      primary? true
      description "Takes it out of the book. Refused while anything still names it."
      require_atomic? false
    end

    create :bring_in do
      description "One entry of the shipped book, as `PrayerBook.Book.open/1` brings it in."
      accept [:key, :position | @fields]
      change LumenViae.Rosary.BookEntry.OwnWritesOnly
    end
  end

  attributes do
    attribute :title, :string do
      allow_nil? false
      public? true
      description "Its name (Morning Prayers)."
    end

    attribute :latin_title, :string do
      allow_nil? false
      public? true
      description "Its Latin name."
    end

    attribute :occasion, :string do
      allow_nil? false
      public? true
      description "When it is prayed, in a few words (On waking)."
    end

    attribute :detail, :string do
      allow_nil? false
      public? true
      description "What it is, in one plain sentence."
    end

    attribute :chapter_id, :string do
      public? true
      description "The key of the topic it is shown in."
    end

    attribute :search_words, {:array, :string} do
      allow_nil? false
      default []
      public? true
      constraints nil_items?: false
      description "Other names it is looked for by, beside its titles."
    end

    attribute :prayer_ids, {:array, :string} do
      allow_nil? false
      public? true
      constraints nil_items?: false
      description "The keys of its prayers, in the order they are said."
    end

    attribute :in_eastertide, Types.PrayerOrderVariant do
      public? true

      description "What it becomes from Easter Sunday to the Saturday after Pentecost: a title and prayer_ids. Empty when it does not change."
    end

    attribute :closes_with_marian_antiphon, :boolean do
      allow_nil? false
      default false
      public? true
      description "Whether it ends on the season's song to Mary."
    end
  end
end
