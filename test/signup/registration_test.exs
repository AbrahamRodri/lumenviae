defmodule Signup.RegistrationTest do
  use LumenViae.DataCase, async: true

  import Signup.Test.Fixtures

  describe "the cap" do
    test "spot 60 is held and spot 61 is waitlisted with nothing owed" do
      event = event_fixture(%{capacity: 60})

      for _ <- 1..59, do: {:ok, _} = register(event)

      assert {:ok, sixtieth} = register(event)
      assert sixtieth.status == :held
      assert sixtieth.amount_cents == 2500

      assert {:ok, sixty_first} = register(event)
      assert sixty_first.status == :waitlisted
      assert sixty_first.amount_cents == 0

      event = Signup.get_event!(event.id, actor: organizer(), load: [:spots_taken, :spots_left])
      assert event.spots_taken == 60
      assert event.spots_left == 0
    end

    test "a group counts each ticket and cannot take more than are left" do
      event = event_fixture(%{capacity: 5})

      assert {:ok, group} = register(event, %{quantity: 3})
      assert group.status == :held
      assert group.amount_cents == 7500

      assert {:error, error} = register(event, %{quantity: 3})
      assert Exception.message(error) =~ "only 2 left"

      assert {:ok, %{status: :held}} = register(event, %{quantity: 2})
      assert {:ok, %{status: :waitlisted}} = register(event, %{quantity: 2})
    end

    test "more than the most per order is refused" do
      event = event_fixture(%{max_per_order: 2})
      assert {:error, error} = register(event, %{quantity: 3})
      assert Exception.message(error) =~ "at most 2"
    end

    test "with no waitlist a full event refuses" do
      event = event_fixture(%{capacity: 1, waitlist_enabled: false})
      assert {:ok, _} = register(event)
      assert {:error, error} = register(event)
      assert Exception.message(error) =~ "full"
    end

    test "a cancelled spot is free again" do
      event = event_fixture(%{capacity: 1})
      {:ok, first} = register(event)
      {:ok, second} = register(event)
      assert second.status == :waitlisted

      {:ok, _} = Signup.cancel_registration(first, actor: organizer())
      assert {:ok, promoted} = Signup.promote_registration(second, actor: organizer())
      assert promoted.status == :held
      assert promoted.amount_cents == 2500
    end

    test "promoting fails while the event is still full" do
      event = event_fixture(%{capacity: 1})
      {:ok, _} = register(event)
      {:ok, waiting} = register(event)

      assert {:error, error} = Signup.promote_registration(waiting, actor: organizer())
      assert Exception.message(error) =~ "full"
    end
  end

  describe "the public form" do
    test "is closed for a draft or closed event" do
      for status <- [:draft, :closed] do
        event = event_fixture(%{status: status})
        assert {:error, error} = register(event)
        assert Exception.message(error) =~ "not open"
      end
    end

    test "gives a short code with the event's prefix and a long token" do
      {:ok, registration} = register(event_fixture())
      assert registration.code =~ ~r/^UNV-[2-9A-HJ-NP-Z]{4}$/
      assert String.length(registration.token) >= 20
    end

    test "one email registers once per event, whatever its case" do
      event = event_fixture()
      assert {:ok, _} = register(event, %{email: "Maria@Example.com"})
      assert {:error, error} = register(event, %{email: "maria@example.com"})
      assert Exception.message(error) =~ "already registered"
    end

    test "the same email at two events is one contact" do
      {:ok, a} = register(event_fixture(), %{email: "same@example.com"})
      {:ok, b} = register(event_fixture(), %{email: "same@example.com"})
      assert a.contact_id == b.contact_id
    end

    test "the mailing list is opt-in, and leaving the box unticked keeps an earlier yes" do
      {:ok, first} = register(event_fixture(), %{email: "list@example.com"})
      ticket = Signup.get_ticket!(first.token)
      refute ticket.contact.marketing_opt_in_at

      {:ok, second} =
        register(event_fixture(), %{email: "list@example.com", marketing_opt_in: true})

      assert Signup.get_ticket!(second.token).contact.marketing_opt_in_at

      {:ok, third} = register(event_fixture(), %{email: "list@example.com"})
      assert Signup.get_ticket!(third.token).contact.marketing_opt_in_at
    end

    test "a required question must be answered, and unknown answers are dropped" do
      event =
        event_fixture(%{
          questions: [%{"key" => "parish", "label" => "Parish", "required" => true}]
        })

      assert {:error, error} = register(event)
      assert Exception.message(error) =~ "Parish"

      {:ok, registration} =
        register(event, %{answers: %{"parish" => " Sacred Heart ", "other" => "x"}})

      assert registration.answers == %{"parish" => "Sacred Heart"}
    end

    test "an answer that is not text counts as unanswered, and a long one is cut" do
      required = [%{"key" => "parish", "label" => "Parish", "required" => true}]
      event = event_fixture(%{questions: required})

      assert {:error, error} = register(event, %{answers: %{"parish" => %{"x" => "1"}}})
      assert Exception.message(error) =~ "Parish"

      optional = event_fixture()
      {:ok, registration} = register(optional, %{answers: %{"parish" => ["a", "b"]}})
      assert registration.answers == %{}

      {:ok, registration} =
        register(optional, %{answers: %{"parish" => String.duplicate("a", 900)}})

      assert String.length(registration.answers["parish"]) == 500
    end

    test "the public can read a ticket by token but not list registrations" do
      event = event_fixture()
      {:ok, registration} = register(event)

      assert Signup.get_ticket!(registration.token).id == registration.id
      assert Signup.list_registrations!(event.id) == []
      assert [_] = Signup.list_registrations!(event.id, actor: organizer())
    end
  end

  describe "payment and check-in" do
    test "an organizer marks a held spot paid, and can undo it" do
      {:ok, registration} = register(event_fixture())

      assert {:ok, paid} = Signup.mark_paid(registration, :venmo, actor: organizer())
      assert paid.status == :paid
      assert paid.payment_method == :venmo
      assert paid.paid_by == "organizer@example.com"
      assert paid.paid_at

      assert {:ok, held} = Signup.mark_unpaid(paid, actor: organizer())
      assert held.status == :held
      refute held.paid_at
    end

    test "the public cannot mark anything paid" do
      {:ok, registration} = register(event_fixture())
      assert {:error, %Ash.Error.Forbidden{}} = Signup.mark_paid(registration, :cash)
    end

    test "a page left open cannot act on a registration someone else changed" do
      event = event_fixture(%{capacity: 1})
      {:ok, stale} = register(event)
      {:ok, _cancelled} = Signup.cancel_registration(stale, actor: organizer())
      {:ok, taker} = register(event)
      assert taker.status == :held

      assert {:error, error} = Signup.mark_paid(stale, :cash, actor: organizer())
      assert Exception.message(error) =~ "only a held spot"
      assert {:error, _} = Signup.cancel_registration(stale, actor: organizer())

      event = Signup.get_event!(event.id, actor: organizer(), load: [:spots_taken])
      assert event.spots_taken == 1
    end

    test "a comp is paid but brings in no money" do
      event = event_fixture()
      {:ok, cash} = register(event)
      {:ok, comp} = register(event)
      {:ok, _} = Signup.mark_paid(cash, :cash, actor: organizer())
      {:ok, _} = Signup.mark_paid(comp, :comp, actor: organizer())

      event =
        Signup.get_event!(event.id, actor: organizer(), load: [:paid_spots, :collected_cents])

      assert event.paid_spots == 2
      assert event.collected_cents == 2500
    end

    test "a waitlisted registration cannot be marked paid" do
      event = event_fixture(%{capacity: 1})
      {:ok, _} = register(event)
      {:ok, waiting} = register(event)
      assert {:error, _} = Signup.mark_paid(waiting, :cash, actor: organizer())
    end

    test "check-in needs a paid ticket" do
      {:ok, registration} = register(event_fixture())
      assert {:error, error} = Signup.check_in(registration, actor: organizer())
      assert Exception.message(error) =~ "mark it paid"

      {:ok, paid} = Signup.mark_paid(registration, :cash, actor: organizer())
      assert {:ok, checked_in} = Signup.check_in(paid, actor: organizer())
      assert checked_in.checked_in_at

      assert {:error, _} = Signup.mark_unpaid(checked_in, actor: organizer())
      assert {:ok, undone} = Signup.undo_check_in(checked_in, actor: organizer())
      refute undone.checked_in_at
    end
  end

  describe "walk-ups" do
    test "paid at the table, with no email" do
      event = event_fixture()

      assert {:ok, walk_up} =
               Signup.walk_up(
                 %{
                   event_id: event.id,
                   first_name: "Jose",
                   last_name: "Ruiz",
                   payment_method: :cash
                 },
                 actor: organizer()
               )

      assert walk_up.status == :paid
      assert walk_up.source == "walk-up"
      assert walk_up.paid_by == "organizer@example.com"
    end

    test "paying later is a held spot" do
      event = event_fixture()

      assert {:ok, %{status: :held}} =
               Signup.walk_up(%{event_id: event.id, first_name: "A", last_name: "B"},
                 actor: organizer()
               )
    end

    test "a full event refuses a walk-up rather than waitlisting it" do
      event = event_fixture(%{capacity: 1})
      {:ok, _} = register(event)

      assert {:error, error} =
               Signup.walk_up(%{event_id: event.id, first_name: "A", last_name: "B"},
                 actor: organizer()
               )

      assert Exception.message(error) =~ "full"
    end

    test "the public cannot add a walk-up" do
      event = event_fixture()

      assert {:error, %Ash.Error.Forbidden{}} =
               Signup.walk_up(%{event_id: event.id, first_name: "A", last_name: "B"})
    end
  end

  describe "events" do
    test "cannot open without a price, or without a Venmo handle when Venmo is offered" do
      event = event_fixture(%{status: :draft, price_cents: nil})
      assert {:error, error} = Signup.set_event_status(event, :open, actor: organizer())
      assert Exception.message(error) =~ "price"

      event = event_fixture(%{status: :draft, venmo_handle: nil})
      assert {:error, error} = Signup.set_event_status(event, :open, actor: organizer())
      assert Exception.message(error) =~ "Venmo"

      event = event_fixture(%{status: :draft, payment_methods: []})
      assert {:error, error} = Signup.set_event_status(event, :open, actor: organizer())
      assert Exception.message(error) =~ "cash or Venmo"

      event = event_fixture(%{status: :draft, venmo_handle: nil, payment_methods: [:cash]})
      assert {:ok, %{status: :open}} = Signup.set_event_status(event, :open, actor: organizer())

      free = event_fixture(%{status: :draft, price_cents: 0, payment_methods: []})
      assert {:ok, %{status: :open}} = Signup.set_event_status(free, :open, actor: organizer())
    end

    test "the public sees open and closed events only" do
      for status <- [:open, :closed] do
        event = event_fixture(%{status: status})
        assert Signup.get_public_event!(event.slug).id == event.id
      end

      for status <- [:draft, :archived] do
        event = event_fixture(%{status: status})
        assert_raise Ash.Error.Invalid, fn -> Signup.get_public_event!(event.slug) end
      end
    end
  end
end
