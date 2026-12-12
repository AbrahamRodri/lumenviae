defmodule LumenViae.Rosary.DevotionTally.AddOne do
  @moduledoc """
  Names the row a devotion is counted in - today in the reporting zone,
  the event, the surface, the app version - and adds one to it.

  The first of the day inserts the row with a count of one; every later one
  is the same insert, which meets the row and adds to it in the database, so
  two at once both count.

  ## A ceiling on new rows

  The version is the one part of the row the client words, so a script
  could make up a new one every time and add a row with each. Once an event
  has `@most_versions` versions on a surface in a day, one not yet seen is
  counted under no version. The apps have a handful out at once.
  """
  use Ash.Resource.Change

  import Ash.Expr

  require Ash.Query

  alias LumenViae.CentralTime
  alias LumenViae.Rosary.AppVersion
  alias LumenViae.Rosary.Completion.AppSource

  @most_versions 40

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
    |> Ash.Changeset.before_action(&within_ceiling/1)
  end

  defp within_ceiling(%{attributes: %{app_version: ""}} = changeset), do: changeset

  defp within_ceiling(%{attributes: attributes} = changeset) do
    %{day: day, event: event, surface: surface, app_version: version} = attributes

    # `authorize?: false`: nobody but an admin may read the tallies, and this
    # tells the caller nothing (docs/ARCHITECTURE.md). Served by the
    # identity's own index, whose first three columns these are.
    versions =
      changeset.resource
      |> Ash.Query.filter(day == ^day and event == ^event and surface == ^surface)
      |> Ash.Query.select([:app_version])
      |> Ash.read!(authorize?: false)
      |> Enum.map(& &1.app_version)

    if version in versions or length(versions) < @most_versions,
      do: changeset,
      else: Ash.Changeset.force_change_attribute(changeset, :app_version, "")
  end
end
