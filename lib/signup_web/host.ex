defmodule SignupWeb.Host do
  @moduledoc """
  The web side's seams: everything `SignupWeb` needs from the app it runs
  inside, named once. Today that app is Lumen Viae.

    * `endpoint/0`, `router/0` - for verified routes and absolute URLs.
    * Organizer login - Lumen Viae's admin sign-in. The router pipes the
      organizer pages through its `:admin` pipeline (`RequireAdmin`), and
      every organizer LiveView mounts `organizer_hooks/0`, which load the
      signed-in admin and refuse anyone else. `actor/1` hands that admin to
      the `Signup` domain as the actor.
    * `app_js/0` - the host's LiveView client bundle, the only asset shared.
  """

  def endpoint, do: LumenViaeWeb.Endpoint
  def router, do: LumenViaeWeb.Router

  @doc "The on_mount hooks every organizer LiveView runs, in order."
  def organizer_hooks, do: [{LumenViaeWeb.UserAuth, :require_admin}]

  @doc """
  The on_mount hooks the public pages run: they only look for a signed-in
  organizer, so one can preview a draft event, and refuse nobody.
  """
  def visitor_hooks, do: [{LumenViaeWeb.UserAuth, :default}]

  @doc "The organizer acting, from a LiveView socket or a conn."
  def actor(%{assigns: assigns}), do: assigns[:current_admin]

  @doc "Where an organizer signs in."
  def sign_in_path, do: "/admin/login"

  def app_js, do: "/assets/js/app.js"
end
