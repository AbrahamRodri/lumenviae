defmodule LumenViae.Rosary.RemovedArtwork.PutBack do
  @moduledoc """
  The restore's work, inside its transaction: writes the kept key and
  measurements back through the record's `:record_artwork`, the action an
  upload records through, before the removal row is deleted. A record
  deleted since cannot be restored, and says so.
  """
  use Ash.Resource.Change

  alias LumenViae.Rosary.RemovedArtwork

  @kept [:image_key, :image_width, :image_height, :image_updated_at, :image_variant_widths]

  @impl true
  def change(changeset, _opts, context) do
    opts = Ash.Context.to_opts(context)
    Ash.Changeset.before_action(changeset, &put_back(&1, opts))
  end

  defp put_back(changeset, opts) do
    removed = changeset.data
    resource = RemovedArtwork.resource_for(removed.kind)

    with {:ok, record} when not is_nil(record) <-
           Ash.get(resource, removed.record_id, [not_found_error?: false] ++ opts),
         {:ok, _record} <-
           Ash.update(record, Map.take(removed, @kept), [action: :record_artwork] ++ opts) do
      changeset
    else
      {:ok, nil} ->
        Ash.Changeset.add_error(changeset, message: "#{removed.label} no longer exists")

      {:error, error} ->
        Ash.Changeset.add_error(changeset, error)
    end
  end
end
