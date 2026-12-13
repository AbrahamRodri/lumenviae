defmodule LumenViae.Rosary.BookNovena.KeepTwin do
  @moduledoc """
  Keeps a novena's twin prayer holding its words. Where a part was
  reworded, its old words in the twin become its new ones; where the caller
  gives `twin_english`, the twin takes that whole text as it is. What still
  does not match is refused by the book's own check
  (`LumenViae.Rosary.BookEntry.KeepsTheBook`), which runs after this.

  Parts may say the same words (the Sacred Heart's three invocations), or
  one may hold another's. The twin prints the parts in the order the novena
  first says them, so the one reworded is found by its place. Where the twin
  does not hold them that way, the write is refused and asks for
  `twin_english`.
  """
  use Ash.Resource.Change

  alias Ash.Error.Changes.InvalidChanges
  alias LumenViae.Rosary.BookEntry.OwnWritesOnly
  alias LumenViae.Rosary.BookPrayer

  @impl true
  def change(changeset, _opts, context) do
    opts = Ash.Context.to_opts(context)

    # Prepended, so the twin has its words before the book is checked.
    Ash.Changeset.after_action(
      changeset,
      fn changeset, novena ->
        with {:ok, twin} <- Ash.get(BookPrayer, [key: novena.prayer_id], opts),
             {:ok, english} <- english(twin, changeset, novena),
             {:ok, _twin} <- follow(twin, english, opts) do
          {:ok, novena}
        end
      end,
      prepend?: true
    )
  end

  defp english(twin, changeset, novena) do
    case Ash.Changeset.get_argument(changeset, :twin_english) do
      nil -> reworded(twin.english, words(changeset.data.days), Map.new(words(novena.days)))
      given -> {:ok, given}
    end
  end

  # `said` is kept up with each change, so the next is placed among the words
  # the twin has by then.
  defp reworded(english, before, now) do
    before
    |> Enum.filter(fn {id, text} -> now[id] not in [nil, text] end)
    |> Enum.reduce_while({:ok, english, before}, fn {id, text}, {:ok, english, said} ->
      case replace(english, id, text, now[id], said) do
        {:ok, english} -> {:cont, {:ok, english, List.keyreplace(said, id, 0, {id, now[id]})}}
        :error -> {:halt, {:error, unplaced(id)}}
      end
    end)
    |> case do
      {:ok, english, _said} -> {:ok, english}
      {:error, error} -> {:error, error}
    end
  end

  defp replace(english, id, text, new, said) do
    pieces = String.split(english, text)
    held = for {part, words} <- said, do: {part, length(String.split(words, text)) - 1}

    case Enum.split_while(held, fn {part, _count} -> part != id end) do
      {others, [{^id, 1} | rest]} ->
        before = total(others)

        cond do
          before + total(rest) == 0 ->
            {:ok, Enum.join(pieces, new)}

          length(pieces) - 1 == before + 1 + total(rest) ->
            {first, last} = Enum.split(pieces, before + 1)
            {:ok, Enum.join(first, text) <> new <> Enum.join(last, text)}

          true ->
            :error
        end

      _not_once ->
        :error
    end
  end

  defp total(held), do: held |> Enum.map(&elem(&1, 1)) |> Enum.sum()

  defp unplaced(id) do
    InvalidChanges.exception(
      fields: [:base],
      message:
        "The novena's prayer says the words of #{id} in more than one part, so which to change is not clear. Give the prayer's whole text as well (twin_english)."
    )
  end

  # Each part's own words once, in the order the novena first says them.
  defp words(days) do
    Enum.uniq_by(
      for(day <- days, part <- day.parts, part.id, part.text, do: {part.id, part.text}),
      &elem(&1, 0)
    )
  end

  defp follow(%{english: english} = twin, english, _opts), do: {:ok, twin}

  defp follow(twin, english, opts) do
    twin
    |> OwnWritesOnly.changeset()
    |> Ash.Changeset.for_update(:follow_novena, %{english: english}, opts)
    |> Ash.update()
  end
end
