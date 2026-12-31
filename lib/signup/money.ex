defmodule Signup.Money do
  @moduledoc ~s(Whole-dollar amounts for people: 2500 is "$25", 2550 is "$25.50".)

  def format(nil), do: nil

  def format(cents) when is_integer(cents) do
    dollars = div(cents, 100)
    rest = rem(cents, 100)

    if rest == 0,
      do: "$" <> Integer.to_string(dollars),
      else:
        "$" <>
          Integer.to_string(dollars) <> "." <> String.pad_leading(Integer.to_string(rest), 2, "0")
  end
end
