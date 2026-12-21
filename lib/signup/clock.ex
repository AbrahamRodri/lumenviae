defmodule Signup.Clock do
  @moduledoc """
  Moments (a registration, a payment, a check-in) are stored in UTC and
  shown on the venue's clock, in the event's `timezone`. Uses the `tz`
  database by name, so the app's own default (UTC only) is unchanged.
  """

  @doc "A UTC moment on the event's wall clock, or UTC if the zone is unknown."
  def local(nil, _zone), do: nil

  def local(%DateTime{} = moment, zone) do
    case DateTime.shift_zone(moment, zone || "Etc/UTC", Tz.TimeZoneDatabase) do
      {:ok, local} -> local
      {:error, _} -> moment
    end
  end
end
