defmodule LumenViae.Rosary.PaintingAssignment.KnownSubject do
  @moduledoc """
  An assignment's subject must be something the apps show
  (`LumenViae.Rosary.PaintingSubjects`), so a mistyped id is refused
  instead of saved and never seen.
  """
  use Ash.Resource.Validation

  alias LumenViae.Rosary.PaintingSubjects

  @impl true
  def validate(changeset, _opts, _context) do
    subject = Ash.Changeset.get_attribute(changeset, :subject)

    if PaintingSubjects.known?(subject) do
      :ok
    else
      {:error,
       field: :subject,
       message:
         "is not something the apps show: give <kind>:<id>, the kind one of #{Enum.join(PaintingSubjects.kinds(), ", ")}"}
    end
  end
end
