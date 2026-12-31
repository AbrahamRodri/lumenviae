defmodule SignupWeb.NotFound do
  @moduledoc "No such event or ticket: a 404."
  defexception message: "not found", plug_status: 404
end
