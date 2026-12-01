defmodule LumenViaeWeb.AdventControllerTest do
  use LumenViaeWeb.ConnCase, async: true

  alias LumenViaeWeb.AdventHTML

  test "/advent is the password screen and all 24 days, kept out of search", %{conn: conn} do
    conn = get(conn, "/advent")
    html = html_response(conn, 200)

    assert get_resp_header(conn, "x-robots-tag") == ["noindex, nofollow"]
    assert html =~ ~s(<meta name="robots" content="noindex, nofollow")
    assert html =~ ~s(id="pw")
    assert html =~ "Dec. 1:</span> The Stable"
    assert html =~ "Dec. 24:</span> The Blessed Virgin"
    assert html =~ "Written by a Carmelite nun"
    # Its own page: none of the site's header or menu.
    refute html =~ "skip-link"
  end

  test "has exactly the 24 days, 1 to 24" do
    assert Enum.map(AdventHTML.days(), & &1.day) == Enum.to_list(1..24)
  end

  test "is not in the sitemap" do
    refute File.read!("priv/static/sitemap.xml") =~ "/advent"
  end
end
