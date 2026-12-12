defmodule LumenViae.Rosary.PageViewTally.Origin do
  @moduledoc """
  Where a page view came from, cut down to what may be kept: the referring
  site's host, and the three campaign tags of the link.

  All of it arrives in a request anybody can write, so each part has a
  narrow shape and what does not fit is `""`, never stored in part:

    * **The host** is the referrer's host alone, lower case, without `www.`.
      One of this site's own hosts is no referrer, and neither is a bare
      network address, which could be somebody's home.
    * **A tag** is up to 64 lower-case letters, digits, spaces, dots,
      dashes and underscores, with at most `@most_digits` digits. An email
      address does not fit, and neither do the long ids a newsletter tool
      can make for each reader (a UUID, a hash), so neither reaches the table.

  Give every reader of a campaign the same tag: a tag made for one person
  would be the one way to single somebody out here.
  """

  # The last label starts with a letter, which no IPv4 address's does.
  @host ~r/\A([a-z0-9-]+\.)+[a-z][a-z0-9-]*\z/
  @tag ~r/\A[a-z0-9][a-z0-9 ._-]{0,63}\z/
  # Enough for a date (20261212) and not for an id.
  @most_digits 8

  @doc """
  The origin of a view, from the `Referer` header (or `nil`), the page's
  query parameters and the hosts that are this site's own.
  """
  @spec new(String.t() | nil, map, [String.t()]) :: %{
          referrer_host: String.t(),
          utm_source: String.t(),
          utm_medium: String.t(),
          utm_campaign: String.t()
        }
  def new(referrer, params, own_hosts) do
    %{
      referrer_host: referrer_host(referrer, own_hosts),
      utm_source: tag(params["utm_source"]),
      utm_medium: tag(params["utm_medium"]),
      utm_campaign: tag(params["utm_campaign"])
    }
  end

  defp referrer_host(referrer, own_hosts) when is_binary(referrer) do
    with {:ok, %URI{host: host}} when is_binary(host) <- URI.new(referrer),
         host = plain(host),
         true <- byte_size(host) <= 100 and host =~ @host,
         false <- host in Enum.map(own_hosts, &plain/1) do
      host
    else
      _no_site -> ""
    end
  end

  defp referrer_host(_none, _own_hosts), do: ""

  defp plain(host), do: host |> String.downcase() |> String.replace_prefix("www.", "")

  # A tag given twice arrives as a list, and one in brackets as a map.
  defp tag(value) when is_binary(value) and byte_size(value) <= 256 do
    value = value |> String.trim() |> String.downcase()
    digits = value |> String.replace(~r/[^0-9]/, "") |> String.length()
    if value =~ @tag and digits <= @most_digits, do: value, else: ""
  end

  defp tag(_other), do: ""
end
