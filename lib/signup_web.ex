defmodule SignupWeb do
  @moduledoc """
  The pages of the `Signup` module: the public event page, checkout and
  ticket, and the organizer's registrations, walk-up, check-in, CSV and
  flyer. Its own layout and CSS (`SignupWeb.Layouts`), its own components
  (`SignupWeb.Components`); it shares nothing with the Lumen Viae pages but
  the endpoint, the router and the admin login, all named in
  `SignupWeb.Host`.

      use SignupWeb, :live_view
      use SignupWeb, :html
      use SignupWeb, :controller
  """

  def live_view do
    quote do
      use Phoenix.LiveView
      unquote(html_helpers())
    end
  end

  def html do
    quote do
      use Phoenix.Component
      import Phoenix.Controller, only: [get_csrf_token: 0]
      unquote(html_helpers())
    end
  end

  def controller do
    quote do
      use Phoenix.Controller, formats: [:html]
      import Plug.Conn
      unquote(verified_routes())
    end
  end

  defp html_helpers do
    quote do
      import Phoenix.HTML
      import SignupWeb.Components
      alias Phoenix.LiveView.JS
      unquote(verified_routes())
    end
  end

  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: unquote(SignupWeb.Host.endpoint()),
        router: unquote(SignupWeb.Host.router())
    end
  end

  defmacro __using__(which) when is_atom(which), do: apply(__MODULE__, which, [])
end
