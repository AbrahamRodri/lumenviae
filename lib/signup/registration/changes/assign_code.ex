defmodule Signup.Registration.Changes.AssignCode do
  @moduledoc """
  Gives a new registration its short code (`UNV-4F7K`: the event's prefix
  and four characters with no 0/O or 1/I to misread) and its long random
  token for links.

  The code is checked against the table first and drawn again on a clash;
  the unique index still guards the last word.
  """
  use Ash.Resource.Change

  require Ash.Query

  @alphabet ~c"23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
  @attempts 10

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      event_id = Ash.Changeset.get_attribute(changeset, :event_id)
      prefix = prefix(event_id)

      changeset
      |> Ash.Changeset.force_change_attribute(:code, free_code(prefix, @attempts))
      |> Ash.Changeset.force_change_attribute(:token, token())
    end)
  end

  @doc false
  def token, do: Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)

  defp prefix(nil), do: "REG"

  defp prefix(event_id) do
    Signup.Event
    |> Ash.Query.filter(id == ^event_id)
    |> Ash.Query.select([:code_prefix])
    |> Ash.read_one!(authorize?: false)
    |> case do
      nil -> "REG"
      event -> event.code_prefix
    end
  end

  defp free_code(prefix, attempts) do
    code = prefix <> "-" <> random_chars(4)

    taken? =
      Signup.Registration
      |> Ash.Query.filter(code == ^code)
      |> Ash.exists?(authorize?: false)

    if taken? and attempts > 1, do: free_code(prefix, attempts - 1), else: code
  end

  defp random_chars(n), do: for(_ <- 1..n, into: "", do: <<Enum.random(@alphabet)>>)
end
