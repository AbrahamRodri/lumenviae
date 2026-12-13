defmodule LumenViae.Rosary.BookNovena do
  @moduledoc """
  A novena: days of prayer said one a day, as
  `LumenViae.Rosary.Types.Novena` serves it.

  Each is also one of the book's prayers, its twin (`prayer_id`), which
  holds every day as plain text for a client that does not know novenas.
  The two never drift: words changed here are changed in the twin by the
  same write (`LumenViae.Rosary.BookNovena.KeepTwin`), and a word the twin
  does not hold is refused.

  Reach them through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    fragments: [LumenViae.Rosary.BookEntry.Fragment]

  alias LumenViae.Rosary.BookNovena.KeepTwin
  alias LumenViae.Rosary.Types

  @fields [
    :title,
    :list_title,
    :latin_title,
    :detail,
    :note,
    :origin,
    :chapter_id,
    :feast,
    :chant_ids,
    :search_words,
    :days
  ]

  postgres do
    table "book_novenas"
    repo LumenViae.Repo
    migration_types key: :string, position: :integer
  end

  actions do
    create :create do
      primary? true

      description "Adds a novena. Its twin prayer must be in the book already, holding every word of its days, and in the novena's topic."

      accept [:key, :position | [:prayer_id | @fields]]
      allow_nil_input [:position]
    end

    update :update do
      primary? true
      description "Changes a novena. days replaces every day."
      accept [:position | @fields]
      require_atomic? false

      argument :twin_english, :string,
        description:
          "The twin prayer's whole text, when words are added or taken away. Words only reworded are changed in the twin without it."

      change KeepTwin
    end

    update :reword_part do
      description "Changes one part's own words on every day that says them, and in the twin prayer."
      accept []
      require_atomic? false

      argument :part_id, :string,
        allow_nil?: false,
        description: "The part's id, as its days give it."

      argument :text, :string, allow_nil?: false, description: "Its words, whole."
      argument :title, :string, description: "Its heading. Left out, the heading stays."
      argument :source, :string, description: "Where the words come from. Left out, it stays."

      argument :twin_english, :string,
        description:
          "The twin prayer's whole text. Needed only when the words cannot be placed in it without."

      change LumenViae.Rosary.BookNovena.RewordPart, only_when_valid?: true
      change KeepTwin
    end

    destroy :destroy do
      primary? true
      description "Takes it out of the book. Refused while anything still names it."
      require_atomic? false
    end

    create :bring_in do
      description "One entry of the shipped book, as `PrayerBook.Book.open/1` brings it in."
      accept [:key, :position | @fields ++ [:prayer_id, :painting, :art]]
      change LumenViae.Rosary.BookEntry.OwnWritesOnly
    end
  end

  attributes do
    attribute :title, :string do
      allow_nil? false
      public? true
      description "Its name."
    end

    attribute :list_title, :string do
      public? true
      description "A shorter name for a list. Empty: the title."
    end

    attribute :latin_title, :string do
      public? true
      description "Its Latin name."
    end

    attribute :detail, :string do
      allow_nil? false
      public? true
      description "What it is, in one plain sentence, for its card."
    end

    attribute :note, :string do
      public? true
      description "Where the devotion comes from and how it is prayed."
    end

    attribute :origin, :string do
      public? true
      description "Where its words come from."
    end

    attribute :prayer_id, :string do
      allow_nil? false
      public? true
      description "The key of its twin prayer. It cannot be changed."
    end

    attribute :chapter_id, :string do
      allow_nil? false
      public? true
      description "The key of the topic it is shown in, which must hold its twin."
    end

    attribute :feast, Types.ChantFeastRule do
      public? true

      description "The feast it ends on the eve of: kind fixed (month, day), easter (days_from_easter), last_sunday_of_october or holy_name. Empty when it may be begun on any day."
    end

    attribute :painting, :string do
      public? true

      description "Its painting, by the name the iOS app carries it under. Choose another on the Images page."
    end

    attribute :art, Types.NovenaArt do
      public? true
      description "Its painting as a public file, for an app that does not carry it."
    end

    attribute :chant_ids, {:array, :string} do
      allow_nil? false
      default []
      public? true
      constraints nil_items?: false
      description "Chants that suit it, by the chant library's ids."
    end

    attribute :search_words, {:array, :string} do
      allow_nil? false
      default []
      public? true
      constraints nil_items?: false
      description "Other names it is looked for by, beside its titles."
    end

    attribute :days, {:array, Types.NovenaDay} do
      allow_nil? false
      public? true
      constraints nil_items?: false

      description "Its days in order, numbered from 1, each a title and parts. A part names a prayer (prayer_id) or holds its own words (id, title, text)."
    end
  end
end
