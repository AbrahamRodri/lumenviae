defmodule LumenViaeWeb.AdventController do
  @moduledoc """
  `GET /advent`: the Spiritual Crib (see `LumenViaeWeb.AdventHTML`).

  A whole document of its own, without the site's header, footer or
  script. Marked noindex twice, in the page and in the response header, and
  left out of sitemap.xml and the menu.
  """
  use LumenViaeWeb, :controller

  def show(conn, _params) do
    conn
    |> put_root_layout(false)
    |> put_layout(false)
    |> put_resp_header("x-robots-tag", "noindex, nofollow")
    |> render(:show, days: LumenViaeWeb.AdventHTML.days())
  end
end
