defmodule LumenViae.Rosary.Completion.SetIsVisible do
  @moduledoc """
  Requires the set being completed to be one the public can see.

  A hidden set - one holding an archived meditation, or none yet - answers
  exactly as a set that was never there, so a client cannot use the write
  to learn that a hidden set exists. A Rosary prayed without a set has
  nothing to check; whether it may have none is `Completion.HowPrayed`'s.
  """
  use Ash.Resource.Validation

  require Ash.Query

  alias LumenViae.Rosary.MeditationSet

  @impl true
  def validate(changeset, _opts, context) do
    set_id = Ash.Changeset.get_attribute(changeset, :meditation_set_id)

    if is_nil(set_id) or visible?(set_id, context) do
      :ok
    else
      {:error, field: :meditation_set_id, message: "does not exist"}
    end
  end

  defp visible?(set_id, context) do
    MeditationSet
    |> Ash.Query.for_read(:visible)
    |> Ash.Query.filter(id == ^set_id)
    |> Ash.exists?(Ash.Context.to_opts(context))
  end
end
