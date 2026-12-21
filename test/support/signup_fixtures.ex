defmodule Signup.Test.Fixtures do
  @moduledoc "Events and registrations for the Signup tests."

  @organizer %{email: "organizer@example.com"}

  def organizer, do: @organizer

  def event_fixture(attrs \\ %{}) do
    {status, attrs} = Map.pop(attrs, :status, :open)

    defaults = %{
      slug: "retreat-#{System.unique_integer([:positive])}",
      title: "Unveiled: Intimacy with Jesus",
      kicker: "Sacred Heart Church, Fresno",
      wordmark: "UNVEILED",
      starts_at: ~N[2027-03-20 09:00:00],
      ends_at: ~N[2027-03-20 18:00:00],
      checkin_note: "check-in 8:30",
      venue: "St. Patrick Hall, Sacred Heart Church",
      capacity: 60,
      ticket_label: "Retreat ticket",
      price_cents: 2500,
      venmo_handle: "organizer-handle",
      code_prefix: "UNV",
      questions: [
        %{"key" => "parish", "label" => "Parish", "required" => false},
        %{"key" => "needs", "label" => "Food allergies or access needs", "required" => false}
      ]
    }

    {:ok, event} = Signup.create_event(Map.merge(defaults, attrs), actor: @organizer)

    {:ok, event} =
      Signup.set_event_status(event, status, actor: @organizer)

    event
  end

  def register(event, attrs \\ %{}) do
    n = System.unique_integer([:positive])

    Signup.register(
      Map.merge(
        %{
          event_id: event.id,
          first_name: "Maria",
          last_name: "Lopez #{n}",
          email: "person#{n}@example.com",
          preferred_method: :venmo
        },
        attrs
      )
    )
  end
end
