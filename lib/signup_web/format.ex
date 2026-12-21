defmodule SignupWeb.Format do
  @moduledoc "How dates, times, money and statuses read on Signup's pages."

  @doc "Saturday, March 20, 2027"
  def long_date(%NaiveDateTime{} = at), do: Calendar.strftime(at, "%A, %B %-d, %Y")

  @doc "Sat, March 20, 2027"
  def short_date(%NaiveDateTime{} = at), do: Calendar.strftime(at, "%a, %B %-d, %Y")

  @doc "9:00 AM"
  def time(nil), do: nil
  def time(at), do: Calendar.strftime(at, "%-I:%M %p")

  @doc "9:00 AM to 6:00 PM"
  def time_range(%{starts_at: starts, ends_at: nil}), do: time(starts)
  def time_range(%{starts_at: starts, ends_at: ends}), do: time(starts) <> " to " <> time(ends)

  @doc "Dec 28, for a UTC moment on the event's clock."
  def day(nil, _event), do: nil

  def day(moment, event),
    do: Calendar.strftime(Signup.Clock.local(moment, event.timezone), "%b %-d")

  @doc "8:42 AM, for a UTC moment on the event's clock."
  def clock(nil, _event), do: nil
  def clock(moment, event), do: time(Signup.Clock.local(moment, event.timezone))

  @doc "$25, or the placeholder while the price is undecided."
  def price(%{price_cents: nil}), do: "[price to come]"
  def price(%{price_cents: 0}), do: "Free"
  def price(%{price_cents: cents}), do: Signup.Money.format(cents)

  def money(cents), do: Signup.Money.format(cents)

  def wordmark(%{wordmark: word}) when is_binary(word) and word != "", do: word
  def wordmark(%{title: title}), do: title |> String.split(":") |> hd() |> String.upcase()

  @doc "Held, Paid · Venmo, Waitlist, Cancelled"
  def status(%{status: :paid, payment_method: method}) when not is_nil(method),
    do: "Paid · " <> method_name(method)

  def status(%{status: :paid}), do: "Paid"
  def status(%{status: :held}), do: "Held"
  def status(%{status: :waitlisted}), do: "Waitlist"
  def status(%{status: :cancelled}), do: "Cancelled"
  def status(%{status: :expired}), do: "Expired"

  def method_name(:venmo), do: "Venmo"
  def method_name(:cash), do: "Cash"
  def method_name(:comp), do: "Comp"
  def method_name(_), do: ""

  def source(nil), do: "Web"
  def source("walk-up"), do: "Walk-up"
  def source(other), do: String.capitalize(other)

  def tickets(1), do: "1 ticket"
  def tickets(n), do: "#{n} tickets"

  @doc "The Venmo link that opens a payment with the amount and code filled in."
  def venmo_url(%{venmo_handle: handle}, registration) when is_binary(handle) do
    query =
      URI.encode_query(%{
        "txn" => "pay",
        "amount" => amount_for_venmo(registration.amount_cents),
        "note" => registration.code
      })

    "https://venmo.com/" <> URI.encode(String.trim_leading(handle, "@")) <> "?" <> query
  end

  def venmo_url(_event, _registration), do: nil

  defp amount_for_venmo(cents), do: :erlang.float_to_binary(cents / 100, decimals: 2)

  def handle(nil), do: "[Venmo handle to come]"
  def handle(handle), do: "@" <> String.trim_leading(handle, "@")
end
