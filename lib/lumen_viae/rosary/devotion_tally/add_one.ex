defmodule LumenViae.Rosary.DevotionTally.AddOne do
  @moduledoc """
  Names the row a devotion is counted in - today in the reporting zone,
  the event, the surface, the app version - and adds one to it.

  The first of the day inserts the row with a count of one; every later one
  is the same insert, which meets the row and adds to it in the database, so
  two at once both count.
  """
  use Ash.Resource.Change

  import Ash.Expr

  alias LumenViae.CentralTime
  alias LumenViae.Rosary.AppVersion
  alias LumenViae.Rosary.Completion.AppSource

  # Refused already (an unknown event): its answer is that one error.
  @impl true
  def change(%{valid?: false} = changeset, _opts, _context), do: changeset

  def change(changeset, _opts, _context) do
    version = changeset |> Ash.Changeset.get_argument(:app_version) |> AppVersion.clean()

    changeset
    |> Ash.Changeset.force_change_attributes(%{
      day: CentralTime.today(),
      event: Ash.Changeset.get_argument(changeset, :event),
      surface: AppSource.source(changeset.context[:user_agent]),
      app_version: version || ""
    })
    |> Ash.Changeset.atomic_update(:count, expr(count + 1))
  end
end
