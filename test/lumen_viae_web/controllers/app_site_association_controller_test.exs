defmodule LumenViaeWeb.AppSiteAssociationControllerTest do
  use LumenViaeWeb.ConnCase, async: true

  @path "/.well-known/apple-app-site-association"

  test "is JSON at its own address, naming the app and the invitation's path alone", %{conn: conn} do
    conn = get(conn, @path)

    assert %{"applinks" => %{"details" => [detail]}} = json_response(conn, 200)
    assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]
    assert detail["appIDs"] == ["UMW55JA6M2.com.lumenviae.app"]
    assert Enum.map(detail["components"], & &1["/"]) == ["/pray-together/*"]
  end

  test "answers whatever host and Accept Apple's server sends", %{conn: conn} do
    conn =
      %{conn | host: "lumenviae.org"}
      |> put_req_header("accept", "text/plain")
      |> get(@path)

    assert json_response(conn, 200)
  end
end
