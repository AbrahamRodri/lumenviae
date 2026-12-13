defmodule LumenViae.Rosary.LibraryEdition do
  @moduledoc """
  The version and date of a library document kept in the database, a row
  each: `prayer_book`, and `prayer_book_es`, the Spanish that ships with the
  server (`LumenViae.Rosary.PrayerBook.Book.date_spanish/1`).

  The `prayer_book` row is also what says the document is in the database at all: without
  one, the file that ships with the server is served
  (`LumenViae.Rosary.PrayerBook.Book`).

  `updated_at` moves with every change of version, a removal included, and
  never backwards or not at all: an app compares it before it fetches.
  """
  use Ash.Resource,
    otp_app: :lumen_viae,
    domain: LumenViae.Rosary,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "library_editions"
    repo LumenViae.Repo
    migration_types document: :string, version: :string
  end

  actions do
    defaults [:read]

    read :for_document do
      get? true
      argument :document, :string, allow_nil?: false
      filter expr(document == ^arg(:document))
    end

    create :open do
      accept [:document, :version, :updated_at]
      change LumenViae.Rosary.BookEntry.OwnWritesOnly
    end

    update :revise do
      accept [:version]
      require_atomic? false
      change LumenViae.Rosary.BookEntry.OwnWritesOnly

      change fn changeset, _context ->
        now = DateTime.truncate(DateTime.utc_now(), :second)
        next = DateTime.add(changeset.data.updated_at, 1)

        Ash.Changeset.force_change_attribute(
          changeset,
          :updated_at,
          Enum.max([now, next], DateTime)
        )
      end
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

  attributes do
    integer_primary_key :id
    attribute :document, :string, allow_nil?: false, constraints: [max_length: 40]
    attribute :version, :string, allow_nil?: false, constraints: [max_length: 40]
    attribute :updated_at, :utc_datetime, allow_nil?: false
  end

  identities do
    identity :unique_document, [:document]
  end
end
