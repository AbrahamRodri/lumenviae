defmodule LumenViaeWeb.AppSiteAssociationController do
  @moduledoc """
  `GET /.well-known/apple-app-site-association`: which of the site's links
  open the iPhone app instead of the browser. Apple's servers read it, then
  each phone as it installs or updates the app.

  Apple wants JSON with no redirect, so the route is outside every pipeline.
  Only an invitation's path is named (`LumenViaeWeb.InvitationController`):
  every other page stays a page. The app's half is the associated domain in
  its `Config/app.entitlements`.
  """
  use LumenViaeWeb, :controller

  @app_id "UMW55JA6M2.com.lumenviae.app"

  @association %{
    applinks: %{
      details: [
        %{
          appIDs: [@app_id],
          components: [
            %{"/" => "/pray-together/*", "comment" => "An invitation to pray a Rosary"}
          ]
        }
      ]
    }
  }

  def show(conn, _params) do
    conn
    |> put_resp_header("cache-control", "public, max-age=3600")
    |> json(@association)
  end
end
