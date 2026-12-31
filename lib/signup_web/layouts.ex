defmodule SignupWeb.Layouts do
  @moduledoc """
  Signup's own root layout: Inter for everything, Cinzel only for the
  banner word (both self-hosted under `/fonts`, so no visitor's address
  goes to a font service), and the module's stylesheet inlined from `styles.css`, so
  the pages carry no Lumen Viae CSS. The palette is the event's `theme`
  (`data-theme`), marian by default.
  """
  use SignupWeb, :html

  @external_resource Path.join(__DIR__, "styles.css")
  @css File.read!(Path.join(__DIR__, "styles.css"))

  def css, do: @css

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="csrf-token" content={get_csrf_token()} />
        <meta :if={assigns[:noindex]} name="robots" content="noindex, nofollow" />
        <title>{assigns[:page_title] || "Registration"}</title>
        <link rel="icon" href="/favicon.svg" type="image/svg+xml" />
        <style>
          <%= raw(SignupWeb.Layouts.css()) %>
        </style>
        <script defer phx-track-static type="text/javascript" src={SignupWeb.Host.app_js()}>
        </script>
      </head>
      <body class="su" data-theme={assigns[:theme] || "marian"}>
        {@inner_content}
      </body>
    </html>
    """
  end
end
