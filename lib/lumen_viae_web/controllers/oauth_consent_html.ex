defmodule LumenViaeWeb.OauthConsentHTML do
  @moduledoc """
  The page where a signed-in admin approves or refuses a connection to the
  MCP server, in the console's look. AshAuthentication's consent router
  renders it outside Phoenix's layouts, so it is a whole document.

  It says who is being acted as and what approving allows, because the
  client's name is only what the client called itself.
  """
  use LumenViaeWeb, :html

  def render(:consent, assigns) do
    assigns
    |> Map.put(:__changed__, nil)
    |> Map.put(:returns_to, URI.parse(assigns.redirect_uri).host)
    |> page()
    |> Phoenix.HTML.Safe.to_iodata()
  end

  defp page(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="robots" content="noindex, nofollow" />
        <title>Connect {@client_name} - Lumen Viae Console</title>
        <link rel="icon" href="/favicon.svg" type="image/svg+xml" />
        <link rel="stylesheet" href={~p"/assets/css/app.css"} />
      </head>
      <body class="bg-admin-shell">
        <main class="admin-root min-h-screen bg-admin-shell flex items-center justify-center px-4">
          <div class="w-full max-w-sm bg-admin-surface border border-admin-hairline rounded-lg shadow-admin-raised p-6">
            <h1 class="text-[0.9375rem] font-semibold text-admin-ink mb-2">
              Connect {@client_name}?
            </h1>
            <p class="text-sm text-admin-ink-soft mb-4">
              It will be able to do what you can in the console: read and change meditations, sets,
              authors, mysteries and paintings, and start recordings, which cost money. Its changes
              are recorded as yours.
            </p>
            <p class="text-sm text-admin-ink-soft mb-4">
              Connect only if you just started this from your own Claude. If someone sent you here,
              cancel.
            </p>

            <dl class="text-xs text-admin-ink-soft space-y-1 mb-5">
              <div class="flex gap-2">
                <dt class="font-semibold">Signed in as</dt>
                <dd>{@user.email}</dd>
              </div>
              <div class="flex gap-2">
                <dt class="font-semibold">Returns you to</dt>
                <dd>{@returns_to}</dd>
              </div>
            </dl>

            <form method="post" action={@action_path} class="flex gap-2">
              <input type="hidden" name="_csrf_token" value={@csrf_token} />
              <input type="hidden" name="consent_request" value={@consent_request} />
              <button
                type="submit"
                name="action"
                value="approve"
                class="admin-btn admin-btn-primary flex-1"
              >
                Connect
              </button>
              <button
                type="submit"
                name="action"
                value="deny"
                class="admin-btn admin-btn-secondary flex-1"
              >
                Cancel
              </button>
            </form>
          </div>
        </main>
      </body>
    </html>
    """
  end
end
