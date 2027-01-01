defmodule LumenViae.Rosary.CompletionForms do
  @moduledoc """
  The forms of the Rosary a completion can be recorded for: how it was
  prayed, never who prayed it.

    * `meditation_set` - with a meditation set. The only form that needs a
      set, or for a set built into an app, which has no id here, its
      category (`LumenViae.Rosary.Completion.HowPrayed`). It is what a
      completion that names no form is, which is everything the app builds
      from before the forms existed send.
    * `scriptural` - a verse of Scripture before each Hail Mary.
    * `no_meditation` - the prayers alone: the apps' Audio Rosary, the
      website's Rosary with no meditation.
    * `seven_sorrows` - the chaplet of the Seven Sorrows without a set.
    * `guided` - the apps' Guided Rosary.

  The slugs are a contract with both apps (docs/JSON_API.md, "Recording a
  completion"): add one, never rename one.
  """

  @default "meditation_set"

  @forms [
    {"meditation_set", "Meditation set"},
    {"scriptural", "Scriptural Rosary"},
    {"no_meditation", "No meditation"},
    {"seven_sorrows", "Seven Sorrows chaplet"},
    {"guided", "Guided Rosary"}
  ]

  @slugs Enum.map(@forms, &elem(&1, 0))
  @labels Map.new(@forms)

  @doc "Every form's slug, in display order."
  @spec slugs() :: [String.t()]
  def slugs, do: @slugs

  @doc "What a completion that names no form is."
  @spec default() :: String.t()
  def default, do: @default

  @doc "What the console calls a form; the slug itself for one it does not know."
  @spec label(String.t()) :: String.t()
  def label(slug), do: Map.get(@labels, slug, slug)
end
