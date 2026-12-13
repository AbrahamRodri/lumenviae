defmodule LumenViae.Rosary.BookAntiphon do
  @moduledoc """
  One of the four songs to Mary that close the day, each through its own
  part of the year. Its key is the prayer it is (`hail_holy_queen`). There
  are always four, so there is no action to add one.

  Reach them through `LumenViae.Rosary`; nothing outside
  `lib/lumen_viae/rosary/` names this module.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    fragments: [LumenViae.Rosary.BookEntry.Fragment]

  @fields [:title, :latin_title, :season]

  postgres do
    table "book_antiphons"
    repo LumenViae.Repo
    migration_types key: :string, position: :integer
  end

  actions do
    update :update do
      primary? true
      description "Changes what a song to Mary is called and how its season is named."
      accept [:position | @fields]
      require_atomic? false
    end

    create :bring_in do
      description "One entry of the shipped book, as `PrayerBook.Book.open/1` brings it in."
      accept [:key, :position | @fields ++ [:begins]]
      change LumenViae.Rosary.BookEntry.OwnWritesOnly
    end
  end

  attributes do
    attribute :title, :string do
      allow_nil? false
      public? true
      description "Its English name."
    end

    attribute :latin_title, :string do
      allow_nil? false
      public? true
      description "Its Latin name."
    end

    attribute :season, :string do
      allow_nil? false
      public? true
      description "When it is sung, as the apps print it (Pentecost to Advent)."
    end

    attribute :begins, :string do
      allow_nil? false
      public? true

      description "The day its season begins, which the apps reckon: advent_eve, february_2, easter or pentecost_saturday."
    end
  end
end
