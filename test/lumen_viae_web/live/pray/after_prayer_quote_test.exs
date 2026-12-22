defmodule LumenViaeWeb.Live.Pray.AfterPrayerQuoteTest do
  @moduledoc """
  The line for after praying shows its author under it, except one
  marked `credit_in_credits_only`, which is credited in the app's credits.
  No quote is marked today.
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias LumenViaeWeb.Live.Pray.Completion
  alias LumenViaeWeb.Live.Pray.Sequence

  defp render_quote(quote) do
    (&Completion.after_prayer_quote/1)
    |> render_component(quote: quote)
    |> Floki.parse_fragment!()
  end

  test "a credits-only quote shows its words and no author line" do
    doc =
      render_quote(%{
        "text" => "Pray always.",
        "author" => "An Author",
        "source" => nil,
        "credit_in_credits_only" => true
      })

    assert Floki.text(Floki.find(doc, "blockquote")) =~ "Pray always."
    assert Floki.find(doc, "figcaption") == []
    refute Floki.raw_html(doc) =~ "An Author"
  end

  test "every other quote keeps its author under it" do
    quote = Sequence.quote_after_praying(~D[2026-12-21])

    doc = render_quote(quote)
    assert Floki.text(Floki.find(doc, "figcaption")) =~ quote["author"]
  end
end
