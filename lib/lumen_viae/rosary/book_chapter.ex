defmodule LumenViae.Rosary.BookChapter do
  @moduledoc """
  A chapter of the Prayer Book, which the apps and the website call a
  topic (Confession, Our Lady): its names and its sub-headings, each with
  the prayers under it.

  The apps and the website arrange the topics by key in their own code, so
  there is no action to add or remove one.

  Reach them through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    fragments: [LumenViae.Rosary.BookEntry.Fragment]

  alias LumenViae.Rosary.Types

  @fields [:numeral, :title, :latin_title, :topic, :note, :search_words, :sections]

  postgres do
    table "book_chapters"
    repo LumenViae.Repo
    migration_types key: :string, position: :integer
  end

  actions do
    update :update do
      primary? true
      description "Changes a topic. Sections replace the whole list."
      accept [:position | @fields]
      require_atomic? false
    end

    update :arrange do
      description "Puts a prayer under one sub-heading of the topic, last, or takes it out of the topic."
      accept []
      require_atomic? false
      argument :prayer_id, :string, allow_nil?: false

      argument :section, :string,
        description: "The sub-heading's title. Left out, the prayer is taken out of the topic."

      change LumenViae.Rosary.BookChapter.Arrange, only_when_valid?: true
    end

    create :bring_in do
      description "One entry of the shipped book, as `PrayerBook.Book.open/1` brings it in."
      accept [:key, :position | @fields]
      change LumenViae.Rosary.BookEntry.OwnWritesOnly
    end
  end

  attributes do
    attribute :numeral, :string do
      allow_nil? false
      public? true
      description "Its Roman numeral (IV)."
    end

    attribute :title, :string do
      allow_nil? false
      public? true
      description "Its title in the book."
    end

    attribute :latin_title, :string do
      allow_nil? false
      public? true
      description "Its Latin title."
    end

    attribute :topic, :string do
      public? true
      description "What it is about, in a few words: the name the Prayers page shows."
    end

    attribute :note, :string do
      public? true
      description "The chapter's one italic line."
    end

    attribute :search_words, {:array, :string} do
      allow_nil? false
      default []
      public? true
      constraints nil_items?: false
      description "Other names it is looked for by, beside its titles."
    end

    attribute :sections, {:array, Types.PrayerBookSection} do
      allow_nil? false
      public? true
      constraints nil_items?: false

      description "Its sub-headings in order, each a title and its prayer_ids (prayer keys) in order."
    end
  end
end
