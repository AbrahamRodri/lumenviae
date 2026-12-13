defmodule LumenViaeWeb.API.CompletionFormsTest do
  @moduledoc """
  Every form of the Rosary, recorded over each API: what a client may say
  about how it was prayed, what is refused, and that a client which says
  nothing records exactly what it always has.
  """
  use LumenViaeWeb.ConnCase, async: true

  import LumenViaeWeb.JsonApiHelpers

  alias LumenViae.Repo
  alias LumenViae.Rosary
  alias LumenViae.Rosary.Completion
  alias LumenViae.Test.Addresses
  alias LumenViae.Test.Sets

  @ios "app/7 CFNetwork/3826.500.111 Darwin/25.0.0"

  setup do
    {:ok, set} =
      Rosary.create_meditation_set(
        %{name: "Forms #{System.unique_integer([:positive])}", category: "glorious"},
        actor: admin()
      )

    Sets.with_meditation(set)

    conn =
      build_conn()
      |> put_req_header("fly-client-ip", Addresses.unique_ip())
      |> put_req_header("user-agent", @ios)

    %{set: set, conn: conn}
  end

  defp stored(id), do: Repo.get!(Completion, id)
  defp count, do: Rosary.count_total_completions(actor: admin())

  defp v2(conn, attributes),
    do: post_v2(conn, "/completions", %{data: %{type: "completion", attributes: attributes}})

  defp v2_stored(conn, attributes) do
    body = conn |> v2(attributes) |> v2_response(201)
    body["data"]["id"] |> String.to_integer() |> stored()
  end

  defp v1_stored(conn, params) do
    body = conn |> post(~p"/api/completions", params) |> json_response(201)
    stored(body["data"]["id"])
  end

  describe "a client from before the forms" do
    test "records a meditation set, over every API", %{conn: conn, set: set} do
      for completion <- [
            v1_stored(conn, %{meditation_set_id: set.id}),
            v2_stored(conn, %{meditation_set_id: set.id, prayed_aloud: true})
          ] do
        assert %{form: "meditation_set", category: nil, app_version: nil} = completion
        assert completion.meditation_set_id == set.id
      end
    end

    test "is still told when it leaves the set out", %{conn: conn} do
      before = count()

      for params <- [
            %{},
            %{prayed_aloud: true},
            %{form: "meditation_set"},
            %{form: "meditation_set", category: "cheerful"},
            %{category: "joyful"},
            %{form: "novena", category: "joyful"}
          ] do
        assert %{"error" => %{"message" => "meditation_set_id is required"}} =
                 conn |> post(~p"/api/completions", params) |> json_response(400)
      end

      for attributes <- [%{}, %{form: "meditation_set"}, %{category: "joyful"}] do
        assert [
                 %{
                   "code" => "required",
                   "source" => %{"pointer" => "/data/attributes/meditation_set_id"}
                 }
               ] = conn |> v2(attributes) |> v2_response(400) |> Map.fetch!("errors")
      end

      assert count() == before
    end
  end

  # What both apps send for one of the sets they carry themselves, whose
  # negative id is not this server's.
  describe "a set built into the app" do
    @built_in %{
      form: "meditation_set",
      category: "joyful",
      prayed_aloud: true,
      app_version: "4.5"
    }

    test "is recorded by its category, with no set, over every API", %{conn: conn} do
      assert %{"meditation_set_id" => nil} =
               conn
               |> post(~p"/api/completions", @built_in)
               |> json_response(201)
               |> Map.fetch!("data")

      for completion <- [v1_stored(conn, @built_in), v2_stored(conn, @built_in)] do
        assert %{
                 form: "meditation_set",
                 category: "joyful",
                 meditation_set_id: nil,
                 prayed_aloud: true,
                 app_version: "4.5"
               } = completion
      end
    end

    test "is refused by its negative id, which is never stored", %{conn: conn} do
      before = count()
      attributes = Map.put(@built_in, :meditation_set_id, -1001)

      assert conn |> post(~p"/api/completions", attributes) |> json_response(422)

      assert [%{"source" => %{"pointer" => "/data/attributes/meditation_set_id"}}] =
               conn |> v2(attributes) |> v2_response(400) |> Map.fetch!("errors")

      assert count() == before
    end
  end

  describe "/api/v2" do
    test "records each form that needs no set, answering a null set", %{conn: conn} do
      for form <- ~w(scriptural no_meditation guided) do
        attributes = %{form: form, category: "sorrowful", app_version: "3.2.1"}
        body = conn |> v2(attributes) |> v2_response(201)

        assert %{"completed_at" => _, "meditation_set_id" => nil} = body["data"]["attributes"]
        assert map_size(body["data"]["attributes"]) == 2

        assert %{
                 form: ^form,
                 category: "sorrowful",
                 app_version: "3.2.1",
                 source: "ios",
                 meditation_set_id: nil
               } = body["data"]["id"] |> String.to_integer() |> stored()
      end
    end

    test "the chaplet is of the Seven Sorrows whatever the client says", %{conn: conn} do
      assert v2_stored(conn, %{form: "seven_sorrows"}).category == "seven_sorrows"

      assert v2_stored(conn, %{form: "seven_sorrows", category: "joyful"}).category ==
               "seven_sorrows"
    end

    test "a set prayed as the Scriptural Rosary keeps its set, not a second category", %{
      conn: conn,
      set: set
    } do
      completion =
        v2_stored(conn, %{form: "scriptural", meditation_set_id: set.id, category: "joyful"})

      assert %{form: "scriptural", category: nil} = completion
      assert completion.meditation_set_id == set.id
    end

    test "refuses a form or a category it does not know, and a set that is not there", %{
      conn: conn
    } do
      before = count()

      for {attributes, field} <- [
            {%{form: "novena"}, "form"},
            {%{form: "scriptural", category: "cheerful"}, "category"},
            {%{form: "scriptural", meditation_set_id: 999_999_999}, "meditation_set_id"}
          ] do
        pointer = "/data/attributes/#{field}"

        assert [%{"source" => %{"pointer" => ^pointer}}] =
                 conn |> v2(attributes) |> v2_response(400) |> Map.fetch!("errors")
      end

      assert count() == before
    end

    test "drops an app version that is anything but numbers and dots", %{conn: conn} do
      for version <- ["3.1-5F2B7C1E", "203.0.113.7", "12345.1", "v3", ""] do
        assert v2_stored(conn, %{form: "guided", app_version: version}).app_version == nil
      end

      assert v2_stored(conn, %{form: "guided", app_version: " 3.10 "}).app_version == "3.10"
    end
  end

  describe "POST /api/completions" do
    test "records a form that needs no set, in the same three keys", %{conn: conn} do
      body =
        conn
        |> post(~p"/api/completions", %{
          form: "no_meditation",
          category: "luminous",
          app_version: "3.2"
        })
        |> json_response(201)

      assert %{"id" => id, "completed_at" => _, "meditation_set_id" => nil} = body["data"]
      assert map_size(body["data"]) == 3

      assert %{form: "no_meditation", category: "luminous", app_version: "3.2"} = stored(id)
    end

    test "drops what it cannot use rather than losing the Rosary", %{conn: conn, set: set} do
      completion =
        v1_stored(conn, %{
          meditation_set_id: set.id,
          form: "novena",
          category: 7,
          app_version: %{}
        })

      assert %{form: "meditation_set", category: nil, app_version: nil} = completion
    end
  end

  test "GraphQL records a form without a set, and refuses a set form without one", %{conn: conn} do
    mutation = """
    mutation($input: RecordCompletionInput) {
      recordCompletion(input: $input) {
        result { id meditationSetId }
        errors { code fields }
      }
    }
    """

    record = fn input ->
      LumenViaeWeb.GraphqlHelpers.graphql(conn, mutation, %{input: input})
      |> get_in(["data", "recordCompletion"])
    end

    assert %{"result" => %{"id" => id, "meditationSetId" => nil}, "errors" => []} =
             record.(%{form: "scriptural", category: "joyful", appVersion: "3.2"})

    assert %{form: "scriptural", category: "joyful", app_version: "3.2"} =
             id |> String.to_integer() |> stored()

    assert %{"result" => %{"meditationSetId" => nil}, "errors" => []} =
             record.(%{form: "meditation_set", category: "joyful"})

    assert %{"result" => nil, "errors" => [%{"fields" => ["meditationSetId"]}]} =
             record.(%{prayedAloud: true})
  end
end
