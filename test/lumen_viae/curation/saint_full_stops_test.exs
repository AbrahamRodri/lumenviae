defmodule LumenViae.Curation.SaintFullStopsTest do
  use LumenViae.DataCase, async: true

  import LumenViae.Test.Admins
  import LumenViae.Test.PrayerBook

  alias LumenViae.Curation.SaintFullStops
  alias LumenViae.Rosary

  setup :open

  test "the book's own words take the full stop, a prayer's text does not" do
    # The shipped file has the full stop already; this is the book as a
    # database filled before it has it.
    spoken = Enum.find(Rosary.list_book_prayers!(actor: admin()), &(&1.english =~ ~r/\bSt [A-Z]/))

    {:ok, _prayer} =
      Rosary.update_book_prayer(
        spoken,
        %{title: "Litany of St Joseph", origin: "Translated by Fr Ambrose St John"},
        actor: admin()
      )

    assert [%{entry: entry, lines: [{"title", _old, "Litany of St. Joseph"}], result: :dry_run}] =
             SaintFullStops.run(dry_run: true, actor: admin())

    assert entry == "prayer #{spoken.key}"
    assert prayer(spoken.key).title == "Litany of St Joseph"

    assert [%{result: :ok}] = SaintFullStops.run(actor: admin())

    changed = prayer(spoken.key)
    assert changed.title == "Litany of St. Joseph"
    assert changed.origin == "Translated by Fr Ambrose St John"
    assert changed.english == spoken.english

    assert SaintFullStops.run(actor: admin()) == []
  end
end
