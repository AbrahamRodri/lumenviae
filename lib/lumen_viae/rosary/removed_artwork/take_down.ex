defmodule LumenViae.Rosary.RemovedArtwork.TakeDown do
  @moduledoc """
  The removal's work, inside its transaction: reads the record, clears its
  painting through `:remove_artwork`, and copies what was cleared onto the
  row being written. If either write fails, neither happens.
  """
  use Ash.Resource.Change

  alias LumenViae.Rosary.{Categories, RemovedArtwork}

  @kept [:image_key, :image_width, :image_height, :image_updated_at, :image_variant_widths]

  @impl true
  def change(changeset, _opts, context) do
    opts = Ash.Context.to_opts(context)
    kind = Ash.Changeset.get_argument(changeset, :kind)
    id = Ash.Changeset.get_argument(changeset, :record_id)

    changeset
    |> Ash.Changeset.force_change_attribute(:kind, kind)
    |> Ash.Changeset.force_change_attribute(:record_id, id)
    |> Ash.Changeset.force_change_attribute(:removed_by, admin_email(context.actor))
    |> Ash.Changeset.before_action(&take_down(&1, kind, id, opts))
  end

  defp take_down(changeset, kind, id, opts) do
    with {:ok, record} when not is_nil(record) <-
           Ash.get(RemovedArtwork.resource_for(kind), id, [not_found_error?: false] ++ opts),
         key when is_binary(key) and key != "" <- record.image_key,
         {:ok, _record} <- Ash.update(record, %{}, [action: :remove_artwork] ++ opts) do
      Enum.reduce(
        @kept,
        Ash.Changeset.force_change_attribute(changeset, :label, label(kind, record)),
        fn field, cs ->
          Ash.Changeset.force_change_attribute(cs, field, Map.get(record, field))
        end
      )
    else
      {:ok, nil} ->
        Ash.Changeset.add_error(changeset, field: :record_id, message: "does not exist")

      {:error, error} ->
        Ash.Changeset.add_error(changeset, error)

      _no_painting ->
        Ash.Changeset.add_error(changeset, field: :record_id, message: "has no painting")
    end
  end

  defp label("category_card", card),
    do: Categories.label(card.slug) <> " card"

  defp label(_kind, record), do: record.name

  defp admin_email(%{email: email}) when not is_nil(email), do: to_string(email)
  defp admin_email(_actor), do: nil
end
