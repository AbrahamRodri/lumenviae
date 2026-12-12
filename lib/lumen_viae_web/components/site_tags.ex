defmodule LumenViaeWeb.Components.SiteTags do
  @moduledoc """
  The three website analytics tags, on the public site only:

  - Cloudflare Web Analytics sets no cookie, so its script is in every
    public page. `"spa": false` has it count full page loads only: it would
    otherwise count every address change, and the prayer page changes its
    address at each bead.
  - Google Analytics 4 and Microsoft Clarity set cookies, so the server
    never writes their scripts. It only hands their ids to the consent
    banner, and `assets/js/site_tags.js` loads them after Accept.

  The ids are `config :lumen_viae, :site_tags`, read from the environment in
  `config/runtime.exs`. One that is nil turns its tag off, and with neither
  Google's nor Clarity's the banner and the footer's link go too.

  Only the public root layout draws these. The console has a layout of its
  own and the Advent pages have none, and `drawn?/1` refuses their paths as
  well, so a route that reaches the public layout by mistake still carries
  nothing. See "Analytics tags" in docs/PUBLIC_SITE.md.
  """
  use LumenViaeWeb, :html

  @private_paths ~w(admin advent api mcp)

  attr :request_path, :string, required: true

  @doc "Cloudflare's beacon, for the page's head."
  def cloudflare(assigns) do
    assigns = assign(assigns, :token, drawn?(assigns.request_path) && id(:cloudflare_token))

    ~H"""
    <script
      :if={@token}
      defer
      src="https://static.cloudflareinsights.com/beacon.min.js"
      data-cf-beacon={Jason.encode!(%{token: @token, spa: false})}
    >
    </script>
    """
  end

  attr :request_path, :string, required: true

  @doc """
  The consent banner, drawn hidden: `site_tags.js` shows it until the
  visitor answers, and again from the footer's Cookie settings.
  """
  def consent_banner(assigns) do
    assigns =
      assign(assigns,
        drawn: consent_needed?(assigns.request_path),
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
  def consent_needed?(request_path) do
    drawn?(request_path) and (id(:ga_id) != nil or id(:clarity_id) != nil)
  end

  defp drawn?(request_path) do
    request_path
    |> String.split("/", trim: true)
    |> List.first()
    |> then(&(&1 not in @private_paths))
  end

  defp services(ga_id, nil) when is_binary(ga_id), do: "Google Analytics would"
  defp services(nil, _clarity_id), do: "Microsoft Clarity would"
  defp services(_ga_id, _clarity_id), do: "Google Analytics and Microsoft Clarity would"

  defp id(name), do: :lumen_viae |> Application.get_env(:site_tags, []) |> Keyword.get(name)
end
