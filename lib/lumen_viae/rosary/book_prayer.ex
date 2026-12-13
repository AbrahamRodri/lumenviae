defmodule LumenViae.Rosary.BookPrayer do
  @moduledoc """
  A prayer of the Prayer Book: its words, its names and its credit, as
  `LumenViae.Rosary.Types.BookPrayer` serves it.

  A novena's twin (`LumenViae.Rosary.BookNovena`) is one of these. Its words
  hold every day of the novena, so they change with the novena, through
  `:follow_novena`.

  Reach them through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    fragments: [LumenViae.Rosary.BookEntry.Fragment]

  @fields [
    :title,
    :list_title,
    :latin_title,
    :english_name,
    :english,
    :latin,
    :note,
    :origin,
    :origin_credit,
    :short_credit,
    :search_words
  ]

  postgres do
    table "book_prayers"
    repo LumenViae.Repo
    migration_types key: :string, position: :integer
  end

  actions do
    create :create do
      primary? true

      description "Adds a prayer to the book. It is public at once, on its own page and in search, though no topic or order names it yet."

      accept [:key, :position | @fields]
      allow_nil_input [:position]
    end

    update :update do
      primary? true
      description "Changes a prayer."
      accept [:position | @fields]
      require_atomic? false
    end

    update :follow_novena do
      description "Gives a novena's twin the words its novena now has. Run only by the novena's own write."
      accept [:english]
      require_atomic? false
      change LumenViae.Rosary.BookEntry.OwnWritesOnly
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
      description "The prayer's title on its own page."
    end

    attribute :list_title, :string do
      public? true
      description "A shorter name for a list. Empty: the title."
    end

    attribute :latin_title, :string do
      public? true
      description "Its Latin name. Empty for a prayer composed in English."
    end

    attribute :english_name, :string do
      public? true
      description "The English name set small beneath a prayer known by its Latin one (Memorare)."
    end

    attribute :english, :string do
      allow_nil? false
      public? true

      description "The words, one line per paragraph, versicles and responses marked, a rubric in square brackets."
    end

    attribute :latin, :string do
      public? true

      description "The Latin, pairing with the English line for line, blank lines included. Empty when it has none."
    end

    attribute :note, :string do
      public? true
      description "When or how it is said, in one plain sentence."
    end

    attribute :origin, :string do
      public? true
      description "Who wrote it and when, or the book it is taken from."
    end

    attribute :origin_credit, :boolean do
      allow_nil? false
      default false
      public? true

      description "Whether the origin is a credit owed (an author, a book, a publisher), shown at the foot of the page. False for only a tradition and a century."
    end

    attribute :short_credit, :string do
      public? true

      description "The prayer's author, shown under the title. Shorter than the origin; never a publisher alone."
    end

    attribute :search_words, {:array, :string} do
      allow_nil? false
      default []
      public? true
      constraints nil_items?: false
      description "Other names it is looked for by, beside its titles."
    end
  end
end
