defmodule LumenViae.Repo.Migrations.TakeDownPerpetualHelpArt do
  @moduledoc """
  Clears the picture of the novena to Our Mother of Perpetual Help: a scan
  of a Redemptorist print nobody has given permission for (Abraham, 18 Dec
  2026: "The stuff we have no explicitly given permission for copyright
  archive for now"). `priv/library/prayer_book.json` holds none either.

  The file itself stays on S3, and `down` puts the address back, so it can
  be restored if permission comes. Only that column of that row, and the
  book's edition: its date moves so the apps fetch the book again, and its
  version is changed because a running server keeps the book under it. The
  version served is worked out from the rows
  (`LumenViae.Rosary.PrayerBook.Book`). Nothing to do where the book is
  not in the database, or the picture is already gone.
  """
  use Ecto.Migration

  @key "our_mother_of_perpetual_help"
  @art %{
    "url" =>
      "https://s3.us-east-2.amazonaws.com/lumenviae-images/novenas/art/novena_our_mother_of_perpetual_help-6cecee020429.jpg",
    "bytes" => 493_195,
    "sha256" => "6cecee020429ae72e95f380bc226ffe080c1108180fba9e4275e3d2a7c596184",
    "credit" =>
      "Our Mother of Perpetual Help, after the icon in Sant'Alfonso all'Esquilino, Rome; reproduction from a Redemptorist print (Baclaran), scan by LimosaCorel, via Wikimedia Commons. Public domain."
  }

  def up do
    "UPDATE book_novenas SET art = NULL WHERE key = $1 AND art IS NOT NULL"
    |> repo().query!([@key])
    |> revise("art-down-20261221")
  end

  def down do
    "UPDATE book_novenas SET art = $2 WHERE key = $1 AND art IS NULL"
    |> repo().query!([@key, @art])
    |> revise("art-back-20261221")
  end

  defp revise(%{num_rows: 0}, _version), do: :ok

  defp revise(_changed, version) do
    repo().query!(
      """
      UPDATE library_editions
      SET version = $1,
          updated_at = GREATEST(date_trunc('second', now() AT TIME ZONE 'utc'), updated_at + interval '1 second')
      WHERE document = 'prayer_book'
      """,
      [version]
    )
  end
end
