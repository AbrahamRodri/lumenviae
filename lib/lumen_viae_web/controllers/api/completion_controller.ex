defmodule LumenViaeWeb.API.CompletionController do
  @moduledoc """
  Records a finished Rosary reported by the iOS app.

  ## What the app sends

  `{"meditation_set_id": <JSON integer>, "prayed_aloud": <JSON boolean>}`,
  and from the builds that count every form of the Rosary also `form`
  (`LumenViae.Rosary.CompletionForms`), `category` and `app_version`; with a
  form other than `meditation_set`, or with that form and a category (a set
  built into the app), there may be no set.
  Builds 1.0 to 3.0 send only `meditation_set_id`. `prayed_aloud` says
  whether the spoken Rosary was on; it is a setting inside the app, so it
  needs no prompt, and it is dropped unless it is a real JSON boolean.

  No build of the app, shipped or in development, sends `time_zone` or
  `locale`. The server still accepts both if a client ever does. On iOS
  they are readable from `TimeZone.current` and `Locale.current` with no
  permission dialog, because neither is a protected resource.

  Deliberately not asked for: Core Location. It would put a system prompt
  between somebody and the end of their Rosary, in exchange for a precision
  the dashboard has no use for. The address the request arrives from
  answers roughly where, without anybody being asked anything.

  Everything but `meditation_set_id` (or what stands in for it) is optional
  in the strong sense: an older build that sends nothing else still records a completion, and a
  client that sends a value of the wrong type records one with the value
  dropped here rather than a rejected request.
  """
  use LumenViaeWeb, :controller

  alias LumenViae.Rosary
  alias LumenViae.Rosary.Categories
  alias LumenViae.Rosary.CompletionForms
  alias LumenViaeWeb.ClientIP
  alias LumenViaeWeb.TestTraffic

  action_fallback LumenViaeWeb.API.FallbackController

  @doc """
  Records a rosary completion.
  """
  def create(conn, %{"meditation_set_id" => set_id} = params) do
    record(conn, set_id, params)
  end

  # A Rosary prayed some other way may come without a set, and so may one
  # prayed with a set built into the app, which says its form and category.
  # Anything else is told what it left out.
  #
  # Was a 404, which said "no such set" for a request that never named one.
  # Nothing consumes the status - APIService.send reads it and nothing else -
  # and the envelope is changing in this commit anyway, so it is worth
  # getting right while the window is open.
  def create(conn, params) do
    form = form_param(params)

    if is_nil(form) or (form == CompletionForms.default() and is_nil(category_param(params))) do
      {:error, {:bad_request, "meditation_set_id is required"}}
    else
      record(conn, nil, params)
    end
  end

  defp record(conn, set_id, params) do
    context = %{
      form: form_param(params),
      category: category_param(params),
      app_version: string_param(params, "app_version"),
      ip: ClientIP.from_conn(conn),
      test?: TestTraffic.test?(conn),
      source: "ios",
      time_zone: string_param(params, "time_zone"),
      locale: string_param(params, "locale"),
      prayed_aloud: boolean_param(params, "prayed_aloud")
    }

    case Rosary.record_completion(set_id, context) do
      {:ok, completion} ->
        conn
        |> put_status(:created)
        |> render(:show, completion: completion)

      {:error, error} ->
        {:error, error}
    end
  end

  # A form or a category this server does not know is dropped, as any other
  # unusable optional value is: the completion is worth more than its detail.
  defp form_param(params), do: known(string_param(params, "form"), CompletionForms.slugs())

  defp category_param(params), do: known(string_param(params, "category"), Categories.slugs())

  defp known(value, allowed), do: if(value in allowed, do: value)

  # A JSON body is whatever the caller put in it, so a field that is
  # supposed to be a string may arrive as a number, a list or a map. Only a
  # string is taken; anything else becomes `nil` rather than reaching a
  # changeset that would fail the whole completion over it.
  defp boolean_param(params, key) do
    case Map.get(params, key) do
      value when is_boolean(value) -> value
      _other -> nil
    end
  end

  defp string_param(params, key) do
    case Map.get(params, key) do
      value when is_binary(value) ->
        case String.trim(value) do
          "" -> nil
          trimmed -> trimmed
        end

      _other ->
        nil
    end
  end
end
