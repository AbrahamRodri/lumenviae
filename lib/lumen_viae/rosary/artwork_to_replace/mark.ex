defmodule LumenViae.Rosary.ArtworkToReplace.Mark do
  @moduledoc """
  The mark's work: reads the record and copies its name and the key of
  the painting it shows onto the mark, so the mark lapses once that
  painting is replaced.
  """
  use Ash.Resource.Change

  alias LumenViae.Rosary.{Categories, RemovedArtwork}

  @impl true
  def change(changeset, _opts, context) do
    opts = Ash.Context.to_opts(context)
    kind = Ash.Changeset.get_argument(changeset, :kind)
    id = Ash.Changeset.get_argument(changeset, :record_id)

    changeset
    |> Ash.Changeset.force_change_attribute(:kind, kind)
    |> Ash.Changeset.force_change_attribute(:record_id, id)
    |> Ash.Changeset.force_change_attribute(:marked_by, admin_email(context.actor))
    |> Ash.Changeset.force_change_attribute(:inserted_at, DateTime.utc_now(:second))
    |> Ash.Changeset.before_action(&copy_painting(&1, kind, id, opts))
  end

  defp copy_painting(changeset, kind, id, opts) do
    with true <- kind in RemovedArtwork.kinds(),
         {:ok, record} when not is_nil(record) <-
           Ash.get(RemovedArtwork.resource_for(kind), id, [not_found_error?: false] ++ opts),
         key when is_binary(key) and key != "" <- record.image_key do
      changeset
      |> Ash.Changeset.force_change_attribute(:label, label(kind, record))
      |> Ash.Changeset.force_change_attribute(:image_key, key)
    else
      false ->
        changeset

      {:ok, nil} ->
        Ash.Changeset.add_error(changeset, field: :record_id, message: "does not exist")

      {:error, error} ->
        Ash.Changeset.add_error(changeset, error)

      _no_painting ->
        Ash.Changeset.add_error(changeset, field: :record_id, message: "has no painting")
    end
  end

  defp label("category_card", card), do: Categories.label(card.slug) <> " card"
  defp label(_kind, record), do: record.name

  defp admin_email(%{email: email}) when not is_nil(email), do: to_string(email)
  defp admin_email(_actor), do: nil
end
