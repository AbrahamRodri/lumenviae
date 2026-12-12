defmodule LumenViae.Rosary.PaintingLibrary do
  @moduledoc """
  The apps' paintings as one document, for a client that shows them
  offline: `GET /api/v2/paintings` and GraphQL's `paintingLibrary`. The
  paintings are `LumenViae.Rosary.Painting` rows and what each is shown
  with `LumenViae.Rosary.PaintingAssignment` rows, both the console's.

  There is no table here. `:current` answers with the one document there
  is, carrying a `version` that fingerprints everything it serves, as
  `LumenViae.Rosary.PrayerBook` does: the bare request is how a device asks
  whether its saved copy is current, and a client names the sections it
  wants in `fields[painting_library]=` (GraphQL: the selection set).

  Only a published painting is served, and an assignment only when its
  painting is: a client with neither shows the copy it carries.
  """
  use Ash.Resource,
    domain: LumenViae.Rosary,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshGraphql.Resource, AshJsonApi.Resource]

  alias LumenViae.Rosary.PaintingLibrary.Section
  alias LumenViae.Rosary.Types

  graphql do
    type :painting_library
    encode_primary_key? false
    derive_filter? false
    derive_sort? false
  end

  # The sections are not defaults: asking whether a copy is current costs
  # two short fields.
  json_api do
    type "painting_library"
    default_fields [:version, :updated_at]
    derive_filter? false
    derive_sort? false
  end

  actions do
    read :current do
      primary? true
      get? true

      description "The apps' paintings and what each is shown with, as one document. There is only ever one."

      prepare LumenViae.Rosary.PaintingLibrary.Current
    end
  end

  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end

    policy action(:current) do
      authorize_if always()
    end
  end

  attributes do
    attribute :id, :string do
      primary_key? true
      allow_nil? false
      public? true
      description "Always `current`: there is one document."
    end

    attribute :version, :string do
      allow_nil? false
      public? true

      description "Fingerprints everything the document serves: a device whose copy has the same version holds every current painting's address and assignment. Compare it; do not parse it."
    end

    attribute :updated_at, :utc_datetime do
      allow_nil? false
      public? true
      description "When a painting or an assignment last changed."
    end
  end

  calculations do
    calculate :paintings, {:array, Types.LibraryPainting}, {Section, section: :paintings} do
      allow_nil? false
      public? true
      constraints nil_items?: false

      description "Every published painting, by name. Served only when named in `fields[painting_library]`."
    end

    calculate :assignments, {:array, Types.PaintedSubject}, {Section, section: :assignments} do
      allow_nil? false
      public? true
      constraints nil_items?: false

      description "Which painting each thing in the app is shown with, by subject. A subject not listed keeps the painting the app carries for it. Served only when named in `fields[painting_library]`."
    end
  end
end
