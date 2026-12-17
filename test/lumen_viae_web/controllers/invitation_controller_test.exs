defmodule LumenViaeWeb.InvitationControllerTest do
  use LumenViaeWeb.ConnCase, async: true

  alias LumenViae.Rosary
  alias LumenViae.Test.{Admins, Sets}

  defp page(conn, path), do: conn |> get(path) |> html_response(200)

  defp set(category) do
    {:ok, set} =
      Rosary.create_meditation_set(
        %{name: "St. Alphonsus <Liguori>", category: category},
        actor: Admins.admin()
      )

    set
  end

  describe "what is prayed" do
    test "names the mysteries and the form", %{conn: conn} do
      assert (html = page(conn, "/pray-together/joyful/scriptural")) =~ "The Joyful Mysteries"
      assert html =~ "The Scriptural Rosary"
      assert html =~ "lumenviae://pray-together/joyful/scriptural"

      assert (html = page(conn, "/pray-together/seven_sorrows/aloud")) =~
               "The Seven Sorrows of Mary"

      assert html =~ "The Audio Rosary"
      assert page(conn, "/pray-together/glorious/app") =~ "With a meditation before each mystery"
    end

    test "names a meditation set, escaped, and where to pray it here", %{conn: conn} do
      set = "sorrowful" |> set() |> Sets.with_meditation()
      html = page(conn, "/pray-together/sorrowful/#{set.id}")

      assert html =~ "With the meditations of St. Alphonsus &lt;Liguori&gt;"
      assert html =~ ~s(href="/meditation-sets/#{set.id}/pray")
      assert html =~ "lumenviae://pray-together/sorrowful/#{set.id}"
    end

    test "speaks the reader's language", %{conn: conn} do
      html =
        conn
        |> put_req_header("accept-language", "es-MX,es;q=0.9,en;q=0.8")
        |> page("/pray-together/joyful/aloud")

      assert html =~ ~s(<html lang="es">)
      assert html =~ "Los Misterios Gozosos"
      assert html =~ "app-store-badge-es.svg"
      assert page(conn, "/pray-together/joyful/aloud") =~ ~s(<html lang="en">)
    end
  end

  describe "a link anybody could have written" do
    test "a set that is hidden, of other mysteries or no set at all leaves the mysteries alone",
         %{conn: conn} do
      hidden = set("joyful")
      other = "sorrowful" |> set() |> Sets.with_meditation()

      for form <- [hidden.id, other.id, "999999999", "99999999999999999999", "-1", "1e3", "sung"] do
        html = page(conn, "/pray-together/joyful/#{form}")
        assert html =~ "The Joyful Mysteries"
        refute html =~ "Alphonsus"
        refute html =~ "lumenviae://"
      end
    end

    test "mysteries that are not known leave the Rosary alone", %{conn: conn} do
      for path <- ["", "/cheerful", "/cheerful/aloud", "/%3Cscript%3E/aloud"] do
        html = page(conn, "/pray-together#{path}")
        assert html =~ "The Holy Rosary"
        refute html =~ "cheerful"
        refute html =~ "lumenviae://"
      end
    end
  end

  describe "the intention and the hour, which the server never has" do
    setup %{conn: conn}, do: %{conn: get(conn, "/pray-together/joyful/aloud")}

    test "nothing on the page could send the address on", %{conn: conn} do
      html = html_response(conn, 200)

      # One script, the page's own: no LiveView, no analytics tag
      assert [_before, _script] = String.split(html, "<script")
      refute html =~ "app.js"
      refute html =~ "csrf-token"
      refute html =~ "site-consent"
      refute html =~ "cloudflare-beacon"
      assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
    end

    test "the script is the only one allowed, and may reach nothing", %{conn: conn} do
      assert [policy] = get_resp_header(conn, "content-security-policy")
      assert policy =~ "default-src 'none'"
      refute policy =~ "connect-src"
      assert [_, nonce] = Regex.run(~r/script-src 'nonce-([^']+)'/, policy)
      assert html_response(conn, 200) =~ ~s(<script nonce="#{nonce}">)
    end

    test "they are written as text, never as markup", %{conn: conn} do
      html = html_response(conn, 200)
      assert html =~ "textContent"
      refute html =~ "innerHTML"
      refute html =~ "insertAdjacentHTML"
      refute html =~ "document.write"
    end

    test "it is kept out of search", %{conn: conn} do
      assert get_resp_header(conn, "x-robots-tag") == ["noindex, nofollow"]
      refute File.read!("priv/static/sitemap.xml") =~ "/pray-together"
    end
  end
end
