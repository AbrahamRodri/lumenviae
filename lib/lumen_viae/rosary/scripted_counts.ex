defmodule LumenViae.Rosary.ScriptedCounts do
  @moduledoc """
  Finds what scripts and tests left in the figures before they were kept
  out, and deletes it when told to. `LumenViae.Release.scripted_counts/1` is
  the way in.

  No row keeps a user agent, so only what a row does say can be asked:

    * a completion or a devotion whose surface is `"other"`: its user agent
      was neither app's. Most are scripts; a real client with no agent, or
      one we do not know, is among them, so read the list. v1's route always
      stores `"ios"`, so a script that used it is not;
    * a completion from one of the `prefixes` named (`"203.0.113.0"`), the
      stored network prefix of a place known to run tests. It takes the
      real prayers from there with it, so it is never assumed.

  A page view says only its day, page and origin, so one opened by a script
  cannot be told from any other, and none is listed.
  """

  alias LumenViae.Rosary.Completion
  alias LumenViae.Rosary.DevotionTally

  require Ash.Query

  @doc "The rows that match, oldest first: `%{completions:, devotions:}`."
  def list(prefixes, opts) when is_list(prefixes) do
    %{
      completions:
        Completion
        |> Ash.Query.filter(source == "other" or ip_prefix in ^prefixes)
        |> Ash.Query.sort(completed_at: :asc, id: :asc)
        |> Ash.read!(opts),
      devotions:
        DevotionTally
        |> Ash.Query.filter(surface == "other")
        |> Ash.Query.sort(day: :asc, id: :asc)
        |> Ash.read!(opts)
    }
  end

  @doc "Deletes exactly the rows `list/2` found, all or none."
  def delete(%{completions: completions, devotions: devotions}, opts) do
    {:ok, _} =
      Ash.transact([Completion, DevotionTally], fn ->
        Enum.each(completions ++ devotions, &Ash.destroy!(&1, opts))
      end)

    :ok
  end
end
