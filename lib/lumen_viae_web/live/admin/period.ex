defmodule LumenViaeWeb.Live.Admin.Period do
  @moduledoc """
  The periods the console's figures can be read over, shared by the
  Completions and Analytics screens: Central calendar days, today included
  (`LumenViae.Rosary.period/1`), or all time. A period is the `days` in the
  page's query string.
  """

  @options [
    {"Today", "1"},
    {"7 days", "7"},
    {"30 days", "30"},
    {"90 days", "90"},
    {"A year", "365"},
    {"All time", "all"}
  ]
  @default "30"

  @doc "The choices, as `{label, value}` for a select."
  def options, do: @options

  @doc "The value a page opens on."
  def default, do: @default

  @doc "Whether `value` is one of the choices."
  def valid?(value), do: Enum.any?(@options, fn {_label, v} -> v == value end)

  @doc "A choice's number of days; `nil` for all time. No choice is the default."
  def days(nil), do: days(@default)
  def days("all"), do: nil
  def days(value), do: String.to_integer(value)

  @doc "A choice's label. No choice is the default."
  def label(nil), do: label(@default)
  def label(value), do: Enum.find_value(@options, fn {label, v} -> v == value && label end)
end
