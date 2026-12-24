defmodule SignupWeb.FeaturedController do
  @moduledoc """
  `/retreat`: a short link to the featured event, for flyers and word of
  mouth. The slug is config (`config :lumen_viae, Signup, featured_slug:`),
  so the next event takes the link over without a deploy of new code.
  Query parameters (`?src=flyer`) are carried along.
  """
  use SignupWeb, :controller

  def show(conn, params) do
    case Application.get_env(:lumen_viae, Signup, [])[:featured_slug] do
      nil ->
        raise SignupWeb.NotFound, "no featured event"

      slug ->
        query = Map.take(params, ["src"])
        path = if query == %{}, do: ~p"/e/#{slug}", else: ~p"/e/#{slug}?#{query}"
        redirect(conn, to: path)
    end
  end
end
