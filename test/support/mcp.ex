defmodule LumenViae.Test.Mcp do
  @moduledoc """
  Connects to the MCP server the way Claude does: registers a client, has an
  admin approve it, and trades the code for tokens, all over HTTP. Then
  calls tools with the token.
  """
  import Phoenix.ConnTest
  import Plug.Conn

  alias LumenViae.Test.Admins

  @endpoint LumenViaeWeb.Endpoint
  @callback_url "https://claude.ai/api/mcp/auth_callback"

  def callback_url, do: @callback_url

  @doc "Registers a client and returns its id."
  def register(attrs \\ %{}) do
    build_conn()
    |> json_post(
      "/oauth/register",
      Map.merge(
        %{
          client_name: "Claude",
          redirect_uris: [@callback_url],
          grant_types: ["authorization_code", "refresh_token"],
          response_types: ["code"],
          token_endpoint_auth_method: "none"
        },
        attrs
      )
    )
  end

  @doc "The address a client sends the admin to, and the secret it keeps."
  def authorize_path(client_id, redirect_uri \\ @callback_url) do
    verifier = Base.url_encode64(:crypto.strong_rand_bytes(48), padding: false)
    challenge = Base.url_encode64(:crypto.hash(:sha256, verifier), padding: false)

    query =
      URI.encode_query(%{
        response_type: "code",
        client_id: client_id,
        redirect_uri: redirect_uri,
        scope: "mcp",
        state: "state",
        resource: LumenViaeWeb.Endpoint.url() <> "/mcp",
        code_challenge: challenge,
        code_challenge_method: "S256"
      })

    {"/oauth/authorize?" <> query, verifier}
  end

  @doc "Connects a client as `admin` and returns the token endpoint's answer."
  def connect(admin) do
    %{"client_id" => client_id} = json_response(register(), 201)
    {path, verifier} = authorize_path(client_id)

    page = build_conn() |> Admins.log_in_admin(admin) |> get(path)
    approved = approve(page)

    %{"code" => code} =
      approved |> redirected_to() |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()

    build_conn()
    |> post("/oauth/token", %{
      grant_type: "authorization_code",
      code: code,
      client_id: client_id,
      redirect_uri: @callback_url,
      code_verifier: verifier
    })
    |> json_response(200)
    |> Map.put("client_id", client_id)
  end

  @doc "Presses Connect on the approval page `conn` was answered with."
  def approve(conn, action \\ "approve") do
    html = html_response(conn, 200)
    fields = html |> LazyHTML.from_document() |> LazyHTML.query("form input")

    params =
      for {name, value} <-
            Enum.zip(LazyHTML.attribute(fields, "name"), LazyHTML.attribute(fields, "value")),
          into: %{"action" => action},
          do: {name, value}

    conn |> recycle() |> post("/oauth/authorize", params)
  end

  @doc "Calls the MCP server with an access token and returns the connection."
  def request(token, method, params \\ %{}) do
    conn = put_req_header(build_conn(), "accept", "application/json, text/event-stream")
    conn = if token, do: put_req_header(conn, "authorization", "Bearer " <> token), else: conn
    json_post(conn, "/mcp", %{jsonrpc: "2.0", id: 1, method: method, params: params})
  end

  @doc "Calls a tool. Returns `{:ok, decoded}` or `{:error, text}`."
  def call_tool(token, name, arguments \\ %{}) do
    %{"result" => %{"content" => [%{"text" => text}]} = result} =
      token
      |> request("tools/call", %{name: name, arguments: arguments})
      |> json_response(200)

    if result["isError"], do: {:error, text}, else: {:ok, Jason.decode!(text)}
  end

  defp json_post(conn, path, body) do
    conn |> put_req_header("content-type", "application/json") |> post(path, Jason.encode!(body))
  end
end
