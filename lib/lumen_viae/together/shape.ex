defmodule LumenViae.Together.Shape do
  @moduledoc """
  What a host's phone may send, checked field by field. Everything here is
  passed on to other people's phones, so anything not named is dropped and
  anything out of range refuses the whole message.
  """

  alias LumenViae.Rosary.Categories

  # How far a phone's reckoning of our clock may be off before ours is used
  @clock_slack 10_000

  @doc """
  The host's choices: `category`, `form` (as an invitation's link names it),
  `voice`, `rate` and `extras`, the prayers after the Rosary.
  """
  def rosary(%{"category" => category, "form" => form, "voice" => voice, "rate" => rate} = given) do
    extras = Map.get(given, "extras", [])

    if category in Categories.slugs() and form?(form) and word?(voice) and
         is_number(rate) and rate >= 0.5 and rate <= 2 and
         is_list(extras) and length(extras) <= 12 and Enum.all?(extras, &word?/1) do
      {:ok, %{category: category, form: form, voice: voice, rate: rate, extras: extras}}
    else
      {:error, :invalid}
    end
  end

  def rosary(_other), do: {:error, :invalid}

  @doc """
  The host's place, or nil before the Rosary has begun: `step` in the
  script with its `mystery`, `bead` and `kind` (so a phone whose script
  differs can still find it), `at` seconds into the recording, whether it is
  `playing`, `finished`, and `as_of`, our clock's milliseconds when that was
  true.
  """
  def place(nil, _now), do: {:ok, nil}

  def place(
        %{
          "step" => step,
          "mystery" => mystery,
          "bead" => bead,
          "kind" => kind,
          "at" => at,
          "playing" => playing
        } = given,
        now
      ) do
    if step in 0..999 and mystery in 0..6 and bead in 0..11 and word?(kind) and
         is_number(at) and at >= 0 and at <= 7200 and is_boolean(playing) do
      {:ok,
       %{
         step: step,
         mystery: mystery,
         bead: bead,
         kind: kind,
         at: at,
         playing: playing,
         finished: given["finished"] == true,
         as_of: as_of(given["as_of"], now)
       }}
    else
      {:error, :invalid}
    end
  end

  def place(_other, _now), do: {:error, :invalid}

  defp as_of(time, now) when is_integer(time) and abs(time - now) <= @clock_slack, do: time
  defp as_of(_other, now), do: now

  defp form?(form) when form in ~w(scriptural aloud app), do: true
  defp form?(form), do: is_binary(form) and form =~ ~r/\A[1-9][0-9]{0,8}\z/

  # A short plain word: a voice's slug, a prayer's id, a segment's kind
  defp word?(word), do: is_binary(word) and word =~ ~r/\A[A-Za-z0-9_:.\-]{1,64}\z/
end
