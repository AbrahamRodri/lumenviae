defmodule LumenViae.Rosary.PrayerBook.Section do
  @moduledoc """
  One section of the Prayer Book (`section: "prayers"`), from the book its
  read was answered with, so every section of one answer is of one version.
  """
  use Ash.Resource.Calculation

  alias LumenViae.Rosary.PrayerBook.Book

  @impl true
  def calculate(records, opts, _context),
    do: Enum.map(records, &Map.fetch!(Book.of(&1).served, opts[:section]))
end
