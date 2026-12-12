defmodule LumenViae.Rosary.DevotionEvents do
  @moduledoc """
  The devotions, other than the Rosary, whose use is counted: the fixed
  vocabulary of `LumenViae.Rosary.DevotionTally` and of
  `POST /api/v2/events`.

  Each names something finished or opened, and nothing about which one: the
  chant that played, the day of the novena and the chapter are not sent.

  The slugs are a contract with both apps (docs/JSON_API.md, "Counting a
  devotion"): add one, never rename one.
  """

  @events [
    {"prayer_book_prayer_prayed", "Prayer Book prayers"},
    {"prayer_book_order_prayed", "Prayer Book orders of prayer"},
    {"novena_day_prayed", "Novena days"},
    {"consecration_day_completed", "Consecration days"},
    {"chant_played", "Chants played"},
    {"missal_day_opened", "Missal days opened"},
    {"office_hour_opened", "Office hours opened"},
    {"reading_chapter_finished", "Spiritual Reading chapters"}
  ]

  @slugs Enum.map(@events, &elem(&1, 0))
  @labels Map.new(@events)

  @doc "Every event's slug, in display order."
  @spec slugs() :: [String.t()]
  def slugs, do: @slugs

  @doc "What the console calls an event; the slug itself for one it does not know."
  @spec label(String.t()) :: String.t()
  def label(slug), do: Map.get(@labels, slug, slug)
end
