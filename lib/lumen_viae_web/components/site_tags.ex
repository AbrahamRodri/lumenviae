defmodule LumenViaeWeb.Components.SiteTags do
  @moduledoc """
  The three website analytics tags, on the public site only:

  - Cloudflare Web Analytics sets no cookie, so it loads with every public
    page. The server writes only its token; `assets/js/site_tags.js` adds the
    script, unless the browser says it is automated.
  - Google Analytics 4 and Microsoft Clarity set cookies, so the server
    never writes their scripts either. It hands their ids to the consent
    banner, and the same file loads them after Accept.

  The ids are `config :lumen_viae, :site_tags`, read from the environment in
  `config/runtime.exs`. One that is nil turns its tag off, and with neither
  Google's nor Clarity's the banner and the footer's link go too.

  Only the public root layout draws these. The console has a layout of its
  own and the Advent pages and the invitation to pray have none, and
  `drawn?/1` refuses their paths as well, so a route that reaches the public layout by mistake still carries
  nothing. It also refuses a crawler, a test (`LumenViaeWeb.TestTraffic`)
  and a server opened at this machine's own address, unless development
  asked for the tags. See "Analytics tags" in docs/PUBLIC_SITE.md.
  """
  use LumenViaeWeb, :html

  alias LumenViaeWeb.TestTraffic

  @private_paths ~w(admin advent api mcp pray-together)
  @this_machine ~w(localhost 127.0.0.1 ::1 [::1])

  attr :conn, Plug.Conn, required: true

  @doc "Cloudflare's token, for the page's head."
  def cloudflare(assigns) do
    assigns = assign(assigns, :token, drawn?(assigns.conn) && id(:cloudflare_token))

    ~H"""
    <meta :if={@token} name="cloudflare-beacon" content={@token} />
    """
  end

  attr :conn, Plug.Conn, required: true

  @doc """
  The consent banner, drawn hidden: `site_tags.js` shows it until the
  visitor answers, and again from the footer's Cookie settings.
  """
  def consent_banner(assigns) do
    assigns =
      assign(assigns,
        drawn: consent_needed?(assigns.conn),
        ga_id: id(:ga_id),
        clarity_id: id(:clarity_id)
      )

    ~H"""
    <section
      :if={@drawn}
      id="site-consent"
      class="site-consent"
      aria-labelledby="site-consent-title"
      lang="en"
      data-ga-id={@ga_id}
      data-clarity-id={@clarity_id}
      hidden
    >
      <h2 id="site-consent-title" class="site-consent__title" tabindex="-1">
        May we use analytics cookies?
      </h2>
      <p class="site-consent__words">
        {services(@ga_id, @clarity_id)} show us how the site is used. No ads, and the site
        works the same if you decline.
        <.link
          navigate="/privacy-policy#cookies"
          class="site-consent__link"
        >Privacy policy</.link>
      </p>
      <p class="site-consent__words" data-role="consent-choice" hidden></p>
      <div class="site-consent__buttons">
        <button type="button" class="btn-gold" data-consent="granted">Accept</button>
        <button type="button" class="btn-gold" data-consent="denied">Decline</button>
      </div>
    </section>
    """
  end

  @doc "Whether this page offers the cookie choice at all."
  def consent_needed?(conn) do
    drawn?(conn) and (id(:ga_id) != nil or id(:clarity_id) != nil)
  end

  defp drawn?(conn) do
    public?(conn.request_path) and
      (conn.host not in @this_machine or id(:on_this_machine) == true) and
      not TestTraffic.uncounted?(conn)
  end

  defp public?(request_path) do
    request_path
    |> String.downcase()
    |> String.split("/", trim: true)
    |> List.first()
    |> then(&(&1 not in @private_paths))
  end

  defp services(ga_id, nil) when is_binary(ga_id), do: "Google Analytics would"
  defp services(nil, _clarity_id), do: "Microsoft Clarity would"
  defp services(_ga_id, _clarity_id), do: "Google Analytics and Microsoft Clarity would"

  defp id(name), do: :lumen_viae |> Application.get_env(:site_tags, []) |> Keyword.get(name)
end
