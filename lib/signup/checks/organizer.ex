defmodule Signup.Checks.Organizer do
  @moduledoc "Passes when the actor may act as an organizer (`Signup.Host.organizer?/1`)."
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "actor is an organizer"

  @impl true
  def match?(actor, _context, _opts), do: Signup.Host.organizer?(actor)
end
