defmodule LumenViae.Console.Catalogue do
  @moduledoc """
  Work on the library that spans records, as tools for an admin's Claude: a
  set's whole order, several records at once, paintings, and history. No
  table; see `LumenViae.Console`.
  """
  use Ash.Resource, domain: LumenViae.Console, authorizers: [Ash.Policy.Authorizer]

  alias LumenViae.Rosary
  alias LumenViae.Rosary.Labels

  # Read and restored by the same names the Images screen and the tools use.
  @kinds [
    :meditation,
    :meditation_set,
    :author,
    :mystery,
    :painting,
    :painting_assignment,
    :book_prayer,
    :book_topic,
    :book_order,
    :marian_song,
    :novena
  ]

  actions do
    action :arrange_set, :map do
      description "Makes a set hold exactly these meditations, in this order."
      argument :set_id, :integer, allow_nil?: false

      argument :meditation_ids, {:array, :integer} do
        allow_nil? false
        constraints max_length: 7, nil_items?: false

        description "Every meditation the set should hold, in prayer order. An empty list empties the set, which hides it."
      end

      run &__MODULE__.arrange/2
    end

    action :relabel_sets, {:array, :map} do
      description "Gives several sets the same labels."

      argument :set_ids, {:array, :integer} do
        allow_nil? false
        constraints min_length: 1, max_length: 200, nil_items?: false
      end

      argument :labels, {:array, :string} do
        allow_nil? false
        constraints max_length: Labels.max_per_set(), nil_items?: false

        description "The labels to give them, the main group first, from: #{Enum.join(Labels.vocabulary(), ", ")}. Empty clears them."
      end

      run &__MODULE__.relabel/2
    end

    action :archive_meditations, :map do
      description "Archives several meditations."

      argument :meditation_ids, {:array, :integer} do
        allow_nil? false
        constraints min_length: 1, max_length: 200, nil_items?: false
      end

      run &__MODULE__.archive/2
    end

    action :unarchive_meditations, :map do
      description "Puts several archived meditations back in circulation."

      argument :meditation_ids, {:array, :integer} do
        allow_nil? false
        constraints min_length: 1, max_length: 200, nil_items?: false
      end

      run &__MODULE__.unarchive/2
    end

    action :list_paintings, {:array, :map} do
      description "Every painting in use."
      run &__MODULE__.paintings/2
    end

    action :list_paintings_to_replace, {:array, :map} do
      description "The paintings in use marked as needing a better image."
      run &__MODULE__.paintings_to_replace/2
    end

    action :read_history, {:array, :map} do
      description "A record's versions, newest first."
      argument :kind, :atom, allow_nil?: false, constraints: [one_of: @kinds]
      argument :record_id, :integer, allow_nil?: false
      run &__MODULE__.history/2
    end

    action :restore_version, :map do
      description "Puts a record back as it stood in one of its versions."
      argument :kind, :atom, allow_nil?: false, constraints: [one_of: @kinds]
      argument :record_id, :integer, allow_nil?: false
      argument :version_id, :string, allow_nil?: false
      run &__MODULE__.restore/2
    end
  end

  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end

    policy always() do
      forbid_if always()
    end
  end

  @doc false
  def arrange(%{arguments: %{set_id: set_id, meditation_ids: ids}}, %{actor: admin}) do
    with {:ok, set} <- Rosary.arrange_meditation_set(set_id, ids, actor: admin) do
      {:ok,
       %{
         id: set.id,
         name: set.name,
         visible: visible?(set.id, admin),
         expected_count: Rosary.expected_meditation_count(set.category),
         meditations:
           for({meditation, order} <- Enum.with_index(set.meditations, 1)) do
             %{
               order: order,
               id: meditation.id,
               title: meditation.title,
               mystery: meditation.mystery.name
             }
           end
       }}
    end
  end

  @doc false
  def relabel(%{arguments: %{set_ids: ids, labels: labels}}, %{actor: admin}) do
    with {:ok, sets} <- Rosary.relabel_meditation_sets(ids, labels, actor: admin) do
      {:ok, Enum.map(sets, &Map.take(&1, [:id, :name, :labels]))}
    end
  end

  # Says which sets the archiving hid, because that is the part an admin
  # may not expect.
  @doc false
  def archive(%{arguments: %{meditation_ids: ids}}, %{actor: admin}) do
    before = hidden_ids(admin)

    with {:ok, meditations} <- Rosary.archive_meditations(ids, actor: admin) do
      hidden = MapSet.difference(hidden_ids(admin), before)
      {:ok, %{archived: titles(meditations), sets_now_hidden: set_names(hidden, admin)}}
    end
  end

  @doc false
  def unarchive(%{arguments: %{meditation_ids: ids}}, %{actor: admin}) do
    before = hidden_ids(admin)

    with {:ok, meditations} <- Rosary.unarchive_meditations(ids, actor: admin) do
      shown = MapSet.difference(before, hidden_ids(admin))
      {:ok, %{restored: titles(meditations), sets_now_visible: set_names(shown, admin)}}
    end
  end

  @credit [:image_alt, :image_title, :image_artist, :image_year, :image_license]

  @doc false
  def paintings(_input, %{actor: admin}) do
    {:ok,
     for painting <- Rosary.paintings_in_use(actor: admin) do
       painting
       |> painting_map()
       |> Map.put(:to_replace, painting.to_replace != nil)
     end}
  end

  defp painting_map(painting) do
    painting
    |> Map.take([:kind, :label, :category, :url, :visible?, :set_count, :subjects])
    |> Map.merge(Map.take(painting.record, @credit))
    |> Map.merge(%{record_id: painting.id, served: painting.served?})
  end

  @doc false
  def paintings_to_replace(_input, %{actor: admin}) do
    {:ok,
     for painting <- Rosary.paintings_to_replace(actor: admin) do
       painting
       |> painting_map()
       |> Map.merge(%{
         mark_id: painting.to_replace.id,
         marked_by: painting.to_replace.marked_by,
         marked_at: painting.to_replace.inserted_at
       })
     end}
  end

  @doc false
  def history(%{arguments: %{kind: kind, record_id: id}}, %{actor: admin}) do
    with {:ok, record} <- fetch(kind, id, admin),
         do: {:ok, record |> Rosary.list_history(actor: admin) |> Enum.map(&without_storage/1)}
  end

  # Where a recording is kept, and the marks made for recording it, are the
  # server's own business, and a restore never puts them back.
  defp without_storage(version),
    do: Map.update!(version, :snapshot, &Map.drop(&1, Rosary.fields_never_restored()))

  @doc false
  def restore(%{arguments: %{kind: kind, record_id: id, version_id: version}}, %{actor: admin}) do
    with {:ok, record} <- fetch(kind, id, admin),
         {:ok, restored} <- Rosary.restore_version(record, version, actor: admin) do
      fields = record |> Rosary.restorable_fields() |> Enum.map(&String.to_existing_atom/1)
      {:ok, Map.take(restored, [:id | fields])}
    end
  end

  defp fetch(:meditation, id, admin), do: Rosary.get_meditation(id, actor: admin)
  defp fetch(:meditation_set, id, admin), do: Rosary.get_meditation_set(id, actor: admin)
  defp fetch(:author, id, admin), do: Rosary.get_author(id, actor: admin)
  defp fetch(:mystery, id, admin), do: Rosary.get_mystery(id, actor: admin)
  defp fetch(:painting, id, admin), do: Rosary.get_painting(id, actor: admin)

  defp fetch(:book_prayer, id, admin), do: Rosary.get_book_prayer(id, actor: admin)
  defp fetch(:book_topic, id, admin), do: Rosary.get_book_chapter(id, actor: admin)
  defp fetch(:book_order, id, admin), do: Rosary.get_book_order(id, actor: admin)
  defp fetch(:marian_song, id, admin), do: Rosary.get_book_antiphon(id, actor: admin)
  defp fetch(:novena, id, admin), do: Rosary.get_book_novena(id, actor: admin)

  defp fetch(:painting_assignment, id, admin),
    do: Rosary.get_painting_assignment(id, actor: admin)

  defp visible?(set_id, admin), do: not MapSet.member?(hidden_ids(admin), set_id)
  defp hidden_ids(admin), do: Rosary.hidden_meditation_set_ids(actor: admin)
  defp titles(meditations), do: Enum.map(meditations, &Map.take(&1, [:id, :title]))

  defp set_names(ids, admin) do
    for set <- Rosary.list_meditation_sets!(actor: admin), MapSet.member?(ids, set.id) do
      Map.take(set, [:id, :name])
    end
  end
end
