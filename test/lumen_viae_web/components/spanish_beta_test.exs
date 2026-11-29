defmodule LumenViaeWeb.Components.SpanishBetaTest do
  @moduledoc """
  The Spanish beta strip and notice: drawn on a Spanish page only, in the
  iPhone app's words, with a report link to the site's address. Showing,
  closing until the next day and the first-time notice are the browser's
  (spanish_beta.js).
  """
  use LumenViaeWeb.ConnCase, async: true

  test "a Spanish page draws the strip and the notice, hidden until the script shows them", %{
    conn: conn
  } do
    doc = conn |> get("/app?lang=es") |> html_response(200) |> Floki.parse_document!()

    [strip] = Floki.find(doc, "#es-beta-strip")
    assert Floki.attribute(strip, "hidden") != []
    assert Floki.attribute(strip, "lang") == ["es"]
    assert Floki.text(strip) =~ "ES · BETA"
    assert Floki.text(strip) =~ "Traducido con IA. Puede tener errores."

    assert doc |> Floki.find("[data-role=es-beta-open]") |> Floki.attribute("aria-label") == [
             "Español, beta. Traducido con inteligencia artificial. Puede tener errores."
           ]

    assert doc |> Floki.find("[data-role=es-beta-close]") |> Floki.attribute("aria-label") == [
             "Cerrar el aviso"
           ]

    [notice] = Floki.find(doc, "dialog#es-beta-notice")
    words = Floki.text(notice)

    for line <- [
          "Lumen Viae en español",
          "Las palabras de esta app se tradujeron al español con inteligencia artificial.",
          "El español está en beta: las grabaciones y algunas meditaciones siguen en inglés.",
          "Si encuentras un error, cuéntanos.",
          "Reportar un error",
          "Entendido",
          "Cada día verás un aviso breve arriba de la pantalla. Puedes cerrarlo."
        ] do
      assert words =~ line
    end

    [report] = notice |> Floki.find("a[href^='mailto:']") |> Floki.attribute("href")
    assert report =~ "mailto:contact@lumenviae.org?"
    assert URI.decode(report) =~ "subject=Error en español"

    assert notice |> Floki.find("[data-role=es-beta-english]") |> Floki.attribute("href") == [
             "/app"
           ]
  end

  test "an English page draws neither", %{conn: conn} do
    for path <- ["/app", "/", "/prayers"] do
      html = conn |> get(path) |> html_response(200)
      refute html =~ "es-beta-strip", path
      refute html =~ "es-beta-notice", path
    end
  end
end
