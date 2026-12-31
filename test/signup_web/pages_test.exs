defmodule SignupWeb.PagesTest do
  use LumenViaeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Signup.Test.Fixtures

  describe "the public pages" do
    test "the event page shows the event and the spots left", %{conn: conn} do
      event = event_fixture(%{capacity: 60, contact_name: "Ana", contact_phone: "(559) 555-0100"})
      {:ok, _} = register(event)

      {:ok, view, html} = live(conn, ~p"/e/#{event.slug}")
      assert html =~ "Unveiled: Intimacy with Jesus"
      assert html =~ "Saturday, March 20, 2027"
      assert html =~ "9:00 AM to 6:00 PM"
      assert html =~ "59 of 60 left"
      assert html =~ "Text Ana at (559) 555-0100"

      html = view |> element("button", "Add") |> render_click()
      assert html =~ ~s(href="/e/#{event.slug}/register?qty=1")
    end

    test "a draft is not found by the public", %{conn: conn} do
      event = event_fixture(%{status: :draft})
      assert_raise SignupWeb.NotFound, fn -> live(conn, ~p"/e/#{event.slug}") end
    end

    test "a full event offers the waitlist", %{conn: conn} do
      event = event_fixture(%{capacity: 1})
      {:ok, _} = register(event)

      {:ok, _view, html} = live(conn, ~p"/e/#{event.slug}")
      assert html =~ "Sold out"
      assert html =~ "Join the waitlist"

      {:ok, _view, html} = live(conn, ~p"/e/#{event.slug}/register")
      assert html =~ "Join the waitlist"
      refute html =~ "Payment"
    end

    test "checkout holds a spot and lands on the ticket with how to pay", %{conn: conn} do
      event = event_fixture(%{venmo_name: "Rosa R."})
      {:ok, view, html} = live(conn, ~p"/e/#{event.slug}/register?qty=2&src=flyer")
      assert html =~ "2 × Retreat ticket" or html =~ "2 &times; Retreat ticket"
      assert html =~ "$50"
      refute html =~ ~s(name="registration[marketing_opt_in]" value="true" checked)

      {:error, {:live_redirect, %{to: "/t/" <> token}}} =
        view
        |> form("#register-form",
          registration: %{
            first_name: "Maria",
            last_name: "Lopez",
            email: "maria@example.com",
            phone: "(559) 555-0142",
            preferred_method: "venmo",
            answers: %{parish: "Sacred Heart"}
          }
        )
        |> render_submit()

      ticket = Signup.get_ticket!(token)
      assert ticket.status == :held
      assert ticket.quantity == 2
      assert ticket.source == "flyer"
      assert ticket.answers == %{"parish" => "Sacred Heart"}

      {:ok, _view, html} = live(conn, ~p"/t/#{token}")
      assert html =~ "Your spot is reserved"
      assert html =~ ticket.code
      assert html =~ "@organizer-handle"
      assert html =~ "Rosa R."

      assert html =~
               "https://venmo.com/organizer-handle?amount=50.00&amp;note=#{ticket.code}&amp;txn=pay"

      refute html =~ "<svg"
    end

    test "a bad email stays on the form", %{conn: conn} do
      event = event_fixture()
      {:ok, view, _html} = live(conn, ~p"/e/#{event.slug}/register")

      html =
        view
        |> form("#register-form", registration: %{first_name: "A", last_name: "B", email: "nope"})
        |> render_submit()

      assert html =~ "enter a valid email"
    end

    test "a paid ticket shows its QR code", %{conn: conn} do
      event = event_fixture()
      {:ok, registration} = register(event)
      {:ok, _} = Signup.mark_paid(registration, :cash, actor: organizer())

      {:ok, _view, html} = live(conn, ~p"/t/#{registration.token}")
      assert html =~ "Paid · Cash"
      assert html =~ "<svg"
      assert html =~ registration.code
    end

    test "a waitlisted ticket shows no way to pay", %{conn: conn} do
      event = event_fixture(%{capacity: 1})
      {:ok, _} = register(event)
      {:ok, waiting} = register(event)

      {:ok, _view, html} = live(conn, ~p"/t/#{waiting.token}")
      assert html =~ "You are on the waitlist"
      refute html =~ "Venmo"
    end

    test "an unknown ticket is not found", %{conn: conn} do
      assert_raise SignupWeb.NotFound, fn -> live(conn, ~p"/t/nope") end
    end

    test "every organizer page needs a signed-in organizer", %{conn: conn} do
      event = event_fixture()
      {:ok, registration} = register(event)

      paths =
        for %{path: "/organize" <> _ = path} <- Phoenix.Router.routes(LumenViaeWeb.Router),
            uniq: true do
          path
          |> String.replace(":slug", event.slug)
          |> String.replace(":id", registration.id)
          |> String.replace(":token", registration.token)
        end

      assert length(paths) >= 10

      for path <- paths do
        assert conn |> get(path) |> redirected_to() == "/admin/login", path
      end
    end

    test "checkout names the ways to pay but not who to pay", %{conn: conn} do
      event = event_fixture(%{venmo_name: "Rosa R."})
      {:ok, _view, html} = live(conn, ~p"/e/#{event.slug}/register")
      assert html =~ "once your spot is held"
      refute html =~ "Rosa R."
      refute html =~ "organizer-handle"
    end

    test "a closed event's checkout goes back to the event page", %{conn: conn} do
      event = event_fixture(%{status: :closed})

      assert {:error, {:live_redirect, %{to: to}}} = live(conn, ~p"/e/#{event.slug}/register")
      assert to == "/e/#{event.slug}"
    end

    test "/retreat goes to the featured event, keeping src", %{conn: conn} do
      conn = get(conn, "/retreat?src=flyer")
      assert redirected_to(conn) == "/e/unveiled-2027?src=flyer"
    end
  end

  describe "the organizer pages" do
    setup :sign_in_admin

    test "registrations list, mark paid and check in", %{conn: conn} do
      event = event_fixture()
      {:ok, registration} = register(event, %{first_name: "Maria", last_name: "Lopez"})

      {:ok, view, html} = live(conn, ~p"/organize/#{event.slug}")
      assert html =~ "Maria Lopez"
      assert html =~ registration.code
      assert html =~ "Mark paid"

      assert view |> element("form[role=search]") |> render_change(%{q: "nobody"}) =~
               "No registrations here yet"

      {:ok, person, _html} = live(conn, ~p"/organize/#{event.slug}/r/#{registration.id}")
      html = person |> element("button", "Paid: Venmo") |> render_click()
      assert html =~ "Marked paid."
      assert html =~ "Paid · Venmo"

      {:ok, scan, html} = live(conn, ~p"/organize/#{event.slug}/check-in/#{registration.token}")
      assert html =~ "Maria Lopez"
      html = scan |> element("button", "Check in") |> render_click()
      assert html =~ "Checked in at"
      assert html =~ "1 of 1 here"
    end

    test "the events list and editing an event", %{conn: conn} do
      event = event_fixture()

      {:ok, view, html} = live(conn, ~p"/organize")
      assert html =~ event.title
      assert has_element?(view, ~s(a[href="/organize/#{event.slug}"]))

      {:ok, view, _html} = live(conn, ~p"/organize/#{event.slug}/edit")

      html =
        view |> form("#event-form", event: %{price: ""}) |> render_submit()

      assert html =~ "set a price before opening registration"

      {:error, {:live_redirect, %{to: to}}} =
        view
        |> form("#event-form", event: %{title: "Unveiled 2027", price: "30"})
        |> render_submit()

      assert to == "/organize/#{event.slug}"
      event = Signup.get_event!(event.id, actor: organizer())
      assert event.title == "Unveiled 2027"
      assert event.price_cents == 3000
    end

    test "the person page walks a spot from held to checked in and back", %{conn: conn} do
      event = event_fixture(%{capacity: 1})
      {:ok, registration} = register(event)
      {:ok, waiting} = register(event)

      {:ok, view, _html} = live(conn, ~p"/organize/#{event.slug}/r/#{registration.id}")
      assert view |> element("button", "Paid: Cash") |> render_click() =~ "Paid · Cash"
      assert view |> element("button", "Check in") |> render_click() =~ "Checked in."
      assert view |> element("button", "Undo check-in") |> render_click() =~ "Check-in undone."
      assert view |> element("button", "Undo paid") |> render_click() =~ "Back to held."
      assert view |> element("button", "Cancel registration") |> render_click() =~ "Cancelled."

      {:ok, view, _html} = live(conn, ~p"/organize/#{event.slug}/r/#{waiting.id}")
      html = view |> element("button", "Move up from the waitlist") |> render_click()
      assert html =~ "Moved up: the spot is held."
    end

    test "the person page says so when someone else changed the registration", %{conn: conn} do
      event = event_fixture()
      {:ok, registration} = register(event)

      {:ok, view, _html} = live(conn, ~p"/organize/#{event.slug}/r/#{registration.id}")
      {:ok, _} = Signup.cancel_registration(registration, actor: organizer())

      html = view |> element("button", "Paid: Cash") |> render_click()
      assert html =~ "Only a held spot can be marked paid"
      assert html =~ "Cancelled"
      assert Signup.get_registration!(registration.id, actor: organizer()).status == :cancelled
    end

    test "check-in search finds by code and takes cash at the door", %{conn: conn} do
      event = event_fixture()
      {:ok, registration} = register(event)

      {:ok, view, _html} = live(conn, ~p"/organize/#{event.slug}/check-in")
      html = view |> element("form[role=search]") |> render_change(%{q: registration.code})
      assert html =~ "Paid: Cash ($25)"

      html = view |> element("button", "Paid: Cash") |> render_click()
      assert html =~ "Check in"
    end

    test "walk-up adds a paid person with no email", %{conn: conn} do
      event = event_fixture()
      {:ok, view, _html} = live(conn, ~p"/organize/#{event.slug}/walk-up")

      html =
        view
        |> form("#walk-up-form",
          walk_up: %{first_name: "Jose", last_name: "Ruiz", payment_method: "cash", quantity: "1"}
        )
        |> render_submit()

      assert html =~ "Added Jose Ruiz, paid"
      assert html =~ "59 of 60 spots left"
    end

    test "opening needs a price", %{conn: conn} do
      event = event_fixture(%{status: :draft, price_cents: nil})
      {:ok, view, _html} = live(conn, ~p"/organize/#{event.slug}")
      html = view |> element("button", "Open registration") |> render_click()
      assert html =~ "Set a price before opening registration"
    end

    test "a new event from the form", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/organize/new")

      {:error, {:live_redirect, %{to: "/organize/test-retreat"}}} =
        view
        |> form("#event-form",
          event: %{
            title: "Test retreat",
            slug: "test-retreat",
            code_prefix: "TST",
            starts_at: "2027-03-20T09:00",
            ends_at: "2027-03-20T18:00",
            capacity: "60",
            price: "25",
            questions: "Parish\nHow did you hear about it? *"
          }
        )
        |> render_submit()

      event = Signup.get_event_by_slug!("test-retreat", actor: organizer())
      assert event.price_cents == 2500
      assert event.starts_at == ~N[2027-03-20 09:00:00]
      assert event.status == :draft

      assert [
               %{"key" => "parish", "required" => false},
               %{"key" => "how_did_you_hear_about_it", "required" => true}
             ] =
               event.questions
    end

    test "the flyer and the CSV", %{conn: conn} do
      event = event_fixture(%{flyer_quote: "But we all beholding the glory of the Lord"})
      {:ok, _} = register(event, %{first_name: "=cmd", last_name: "Lopez, Jr."})

      {:ok, _} =
        register(event, %{first_name: "-2+3+cmd|' /C calc'!A0", phone: "+1 (559) 555-0142"})

      html = conn |> get(~p"/organize/#{event.slug}/flyer") |> html_response(200)
      assert html =~ "UNVEILED"
      assert html =~ "Intimacy with Jesus"
      assert html =~ "<svg"
      assert html =~ "Limited to 60 people"

      conn = get(conn, ~p"/organize/#{event.slug}/export.csv")
      csv = response(conn, 200)
      assert [header, row, second] = String.split(csv, "\r\n", trim: true)
      assert header =~ "code,status,payment,first_name"
      assert row =~ "'=cmd"
      assert row =~ ~s("Lopez, Jr.")
      assert second =~ "'-2+3+cmd"
      assert second =~ ",+1 (559) 555-0142,"
    end
  end
end
