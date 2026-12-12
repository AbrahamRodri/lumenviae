defmodule LumenViae.Rosary.AppVersion do
  @moduledoc """
  The only shape of app version the analytics store: up to four short
  numbers separated by dots (`3.1`, `1.0.12`).

  The field is free text from a client, so anything else is dropped
  rather than stored: a longer string could carry an identifier, and each
  distinct one would be a tally row of its own. Dropped, not refused,
  because an odd version string is no reason to lose a finished Rosary.
  """

  @shape ~r/\A\d{1,4}(\.\d{1,4}){0,3}\z/

  @doc "The version when it has the shape above, otherwise `nil`."
  @spec clean(term) :: String.t() | nil
  def clean(version) when is_binary(version) do
    version = String.trim(version)
    if Regex.match?(@shape, version), do: version
  end

  def clean(_other), do: nil
end
