defmodule LumenViae.Rosary.AppVersion do
  @moduledoc """
  The only shape of app version the analytics store: up to three short
  numbers separated by dots (`3.1`, `1.0.12`), as the App Store and Google
  Play show it. A build number is not part of it.

  The field is free text from a client, so any other text is dropped
  rather than stored. The shape is kept this tight so that nothing longer, a
  network address or an identifier, fits in it. Dropped, not refused,
  because an odd version string is no reason to lose a finished Rosary.
  """

  @shape ~r/\A\d{1,2}(\.\d{1,3}){0,2}\z/

  @doc "The version when it has the shape above, otherwise `nil`."
  @spec clean(term) :: String.t() | nil
  def clean(version) when is_binary(version) do
    version = String.trim(version)
    if Regex.match?(@shape, version), do: version
  end

  def clean(_other), do: nil
end
