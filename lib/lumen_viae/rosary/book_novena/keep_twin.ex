defmodule LumenViae.Rosary.BookNovena.KeepTwin do
  @moduledoc """
  Keeps a novena's twin prayer holding its words. Where a part was
  reworded, its old words in the twin become its new ones; where the caller
  gives `twin_english`, the twin takes that whole text first. What still
  does not match is refused by the book's own check
  (`LumenViae.Rosary.BookEntry.KeepsTheBook`), which runs after this.
  """
  use Ash.Resource.Change

  alias LumenViae.Rosary.BookPrayer

  @impl true
  def change(changeset, _opts, context) do
    opts = Ash.Context.to_opts(context)

    # Prepended, so the twin has its words before the book is checked.
    Ash.Changeset.after_action(
      changeset,
      fn changeset, novena ->
        with {:ok, twin} <- Ash.get(BookPrayer, [key: novena.prayer_id], opts),
             {:ok, _twin} <- follow(twin, english(twin, changeset, novena), opts) do
          {:ok, novena}
        end
      end,
      prepend?: true
    )
  end

  defp english(twin, changeset, novena) do
    given = Ash.Changeset.get_argument(changeset, :twin_english)
    now = words(novena.days)

    for {id, before} <- words(changeset.data.days),
        text = now[id],
        text != before,
        reduce: given || twin.english do
      english -> String.replace(english, before, text)
    end
  end

  defp words(days) do
    for day <- days, part <- day.parts, part.id, part.text, into: %{}, do: {part.id, part.text}
  end

  defp follow(%{english: english} = twin, english, _opts), do: {:ok, twin}

  defp follow(twin, english, opts) do
    twin |> Ash.Changeset.for_update(:follow_novena, %{english: english}, opts) |> Ash.update()
  end
end
