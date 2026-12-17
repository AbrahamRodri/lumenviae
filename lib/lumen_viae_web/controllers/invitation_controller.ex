defmodule LumenViaeWeb.InvitationController do
  @moduledoc """
  `GET /pray-together/:category/:form`: a Rosary somebody was asked to pray,
  for a reader without the iPhone app. With the app, the same link opens the
  app (`LumenViaeWeb.AppSiteAssociationController`).

  The path names the mysteries and the form. The sender's intention and the
  hour are in the link's fragment (`#for=...&at=...`), which a browser does
  not send, so this server never has them. The page's own script reads them
  in the reader's browser and writes them as text.

  That is why this is a plain page and not a LiveView: LiveView sends the
  whole address, fragment included, when it joins, and the analytics tags
  may read it too. The page has no site script and no tag, and its Content
  Security Policy lets the script reach nothing outside the page.

  Anybody can write such a link. A form or a set that is not known leaves
  the mysteries alone; mysteries that are not known leave the Rosary alone.
  The app reads links by the same rules (`RosaryInvitation.swift`): change
  both together. See "The invitation" in docs/PUBLIC_SITE.md.
  """
  use LumenViaeWeb, :controller

  alias LumenViae.Rosary
  alias LumenViae.Rosary.Categories
  alias LumenViaeWeb.InvitationHTML

  def show(conn, params) do
    category = if params["category"] in Categories.slugs(), do: params["category"]
    {form, set} = form(params["form"], category, conn)
    lang = lang(conn)
    nonce = 16 |> :crypto.strong_rand_bytes() |> Base.encode64(padding: false)

    conn
    |> put_root_layout(false)
    |> put_layout(false)
    |> put_resp_header("x-robots-tag", "noindex, nofollow")
    |> put_resp_header("referrer-policy", "no-referrer")
    |> put_resp_header("vary", "accept-language")
    |> put_resp_header("content-security-policy", policy(nonce))
    |> delete_resp_header("content-security-policy-report-only")
    |> render(:show,
      category: category,
      form: form,
      set: set,
      lang: lang,
      t: InvitationHTML.words(lang),
      nonce: nonce
    )
  end

  # Nothing is known of the form without its mysteries.
  defp form(_form, nil, _conn), do: {nil, nil}
  defp form("scriptural", _category, _conn), do: {:scriptural, nil}
  defp form("aloud", _category, _conn), do: {:aloud, nil}

  # The set the app carries itself, which this server does not know
  defp form("app", _category, _conn), do: {:meditations, nil}

  defp form(id, category, conn) when is_binary(id) do
    with true <- id =~ ~r/\A[0-9]{1,9}\z/,
         {:ok, %{category: ^category} = set} <-
           Rosary.fetch_visible_meditation_set(id, actor: conn.assigns[:current_admin]) do
      {:meditations, set}
    else
      _unknown -> {nil, nil}
    end
  end

  defp form(_missing, _category, _conn), do: {nil, nil}

  # The reader's own language, not the sender's: Spanish when the browser
  # asks for it first.
  defp lang(conn) do
    case get_req_header(conn, "accept-language") do
      [accepted | _] -> if accepted =~ ~r/\A\s*es\b/i, do: :es, else: :en
      [] -> :en
    end
  end

  defp policy(nonce) do
    Enum.join(
      [
        "default-src 'none'",
        "script-src 'nonce-#{nonce}'",
        "style-src 'self' 'unsafe-inline'",
        "font-src 'self'",
        "img-src 'self'",
        "base-uri 'none'",
        "form-action 'none'",
        "frame-ancestors 'none'"
      ],
      "; "
    )
  end
end
