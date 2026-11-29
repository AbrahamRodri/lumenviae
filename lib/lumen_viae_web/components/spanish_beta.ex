defmodule LumenViaeWeb.Components.SpanishBeta do
  @moduledoc """
  The Spanish beta notice, as the iPhone app shows it ("Spanish beta
  warning, version 2", lumenviae-app #146): Spanish is a beta and its
  words were translated with AI. Abraham, 14 Nov 2026: "this is important
  needs to go with the spanish".

  Two parts, on a page whose language is Spanish only (the root layout
  draws them when the page sets `html_lang` to "es"):

  - a strip under the site's header: closed with its X it comes back the
    next calendar day, and a tap opens the notice;
  - the notice, a dialog the first time a Spanish page opens in this
    browser, however it is closed.

  The words are the app's, word for word (its Localizable.xcstrings, the
  English source beside each). What the browser remembers (the day the
  strip was closed, the notice seen) stays in its own storage, and
  `spanish_beta.js` does the showing: the strip is drawn hidden.
  """
  use Phoenix.Component

  @contact "contact@lumenviae.org"

  attr :request_path, :string, required: true

  @doc "The strip and the notice it opens, both drawn hidden."
  def notice(assigns) do
    assigns =
      assign(assigns,
        report_href: report_href(assigns.request_path),
        english_href: assigns.request_path
      )

    ~H"""
    <div id="es-beta-strip" class="es-beta-strip" lang="es" hidden>
      <%!-- "Spanish, beta. Translated with artificial intelligence. It may
            have mistakes." / "Opens the notice about Spanish" --%>
      <button
        type="button"
        class="es-beta-strip__open"
        data-role="es-beta-open"
        aria-label="Español, beta. Traducido con inteligencia artificial. Puede tener errores."
        aria-describedby="es-beta-strip-hint"
        aria-haspopup="dialog"
      >
        <span class="es-beta-strip__label" aria-hidden="true">ES · BETA</span>
        <%!-- "Translated with AI. It may have mistakes." --%>
        <span class="es-beta-strip__line" aria-hidden="true">
          Traducido con IA. Puede tener errores.
        </span>
        <span class="hero-chevron-right-mini size-[14px] es-beta-strip__caret" aria-hidden="true" />
      </button>
      <span id="es-beta-strip-hint" hidden>Abre el aviso sobre el español</span>
      <%!-- "Close the notice" --%>
      <button
        type="button"
        class="es-beta-strip__close"
        data-role="es-beta-close"
        aria-label="Cerrar el aviso"
      >
        <span class="hero-x-mark size-[16px]" aria-hidden="true" />
      </button>
    </div>

    <dialog
      id="es-beta-notice"
      class="es-beta-notice"
      lang="es"
      aria-labelledby="es-beta-notice-title"
    >
      <%!-- "Spanish · beta" --%>
      <p class="kicker es-beta-notice__kicker">Español · beta</p>
      <%!-- "Lumen Viae in Spanish" --%>
      <h2 id="es-beta-notice-title" class="es-beta-notice__title">Lumen Viae en español</h2>
      <div class="es-beta-notice__words">
        <%!-- AppLanguage.translationNotice, then betaNotice: "The words of
              this app were translated into Spanish with artificial
              intelligence. The prayers use the Church's traditional texts."
              "Spanish is in beta: the recordings and some meditations are
              still in English." --%>
        <p>
          Las palabras de esta app se tradujeron al español con inteligencia artificial. Las oraciones usan los textos tradicionales de la Iglesia cuando existen.
        </p>
        <p>El español está en beta: las grabaciones y algunas meditaciones siguen en inglés.</p>
        <%!-- "The Rosary's prayers and the prayers from Church sources were
              checked word for word. Texts translated with AI carry a small
              note that says so." --%>
        <p>
          Las oraciones del Rosario y las que vienen de fuentes de la Iglesia se revisaron palabra por palabra. Los textos traducidos con IA llevan una pequeña nota que lo indica.
        </p>
        <%!-- "If you find a mistake, tell us." --%>
        <p>Si encuentras un error, cuéntanos.</p>
      </div>
      <ul class="es-beta-notice__rows">
        <li>
          <%!-- "Report a mistake" --%>
          <a href={@report_href} class="es-beta-notice__row">
            <span class="hero-chat-bubble-oval-left size-[20px]" aria-hidden="true" />
            <span>Reportar un error</span>
            <span class="hero-chevron-right-mini size-[16px]" aria-hidden="true" />
          </a>
        </li>
        <li>
          <%!-- "Use the app in English": on the website, this page in
                English --%>
          <a href={@english_href} class="es-beta-notice__row" data-role="es-beta-english">
            <span class="hero-globe-alt size-[20px]" aria-hidden="true" />
            <span>Usar la app en inglés</span>
            <span class="hero-chevron-right-mini size-[16px]" aria-hidden="true" />
          </a>
        </li>
      </ul>
      <form method="dialog">
        <%!-- "Got it" --%>
        <button type="submit" class="btn-gold es-beta-notice__done" autofocus>Entendido</button>
      </form>
      <%!-- "Each day you will see a short notice at the top of the screen.
            You can close it." --%>
      <p class="es-beta-notice__foot">
        Cada día verás un aviso breve arriba de la pantalla. Puedes cerrarlo.
      </p>
    </dialog>
    """
  end

  # A mistake reported by mail, as the app's: subject "Error en español",
  # the page beneath a rule
  defp report_href(request_path) do
    page = LumenViaeWeb.Endpoint.url() <> request_path <> "?lang=es"

    query =
      URI.encode_query(%{"subject" => "Error en español", "body" => "\n\n—\n" <> page}, :rfc3986)

    "mailto:" <> @contact <> "?" <> query
  end
end
