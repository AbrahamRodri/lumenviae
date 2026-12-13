defmodule LumenViaeWeb.Live.Meditations.Helpers do
  @moduledoc """
  Helper functions for meditation-related LiveViews.
  """

  alias LumenViaeWeb.Live.Meditations.Filtering

  @doc """
  Filters meditations based on assigns containing filter_category, filter_author, and search_query.
  Archived ones are left out when the assigns hold `include_archived: false`.
  """
  def filtered_meditations(assigns) do
    Filtering.filter_meditations(assigns.meditations, %{
      category: assigns.filter_category,
      author: assigns.filter_author,
      query: assigns.search_query,
      status: if(Map.get(assigns, :include_archived, true), do: nil, else: "active")
    })
  end
end
