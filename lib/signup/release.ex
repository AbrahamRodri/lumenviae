defmodule Signup.Release do
  @moduledoc """
  One-off tasks for a production shell, run on the live node:

      bin/lumen_viae rpc "Signup.Release.create_unveiled()"

  They run with `authorize?: false` because whoever holds that shell
  already holds the database, as `LumenViae.Release` does.
  """

  @doc """
  Creates the Unveiled retreat as a draft, if it is not there yet. The
  price, the Venmo handle and name, and who to text are still to be
  decided, so they are left empty: fill them in on the event form, then
  open registration from the registrations page.
  """
  def create_unveiled do
    case Signup.get_event_by_slug("unveiled-2027", authorize?: false) do
      {:ok, event} -> {:ok, :already_there, event.id}
      {:error, _} -> Signup.create_event(unveiled(), authorize?: false)
    end
  end

  @doc false
  def unveiled do
    %{
      slug: "unveiled-2027",
      title: "Unveiled: Intimacy with Jesus",
      kicker: "Sacred Heart Church, Fresno",
      wordmark: "UNVEILED",
      tagline: "A day of encounter, intimacy and healing",
      description:
        "Talks, small groups, the Rosary, lunch, Adoration and Confession, Holy Mass and a Healing Service.",
      starts_at: ~N[2027-03-20 09:00:00],
      ends_at: ~N[2027-03-20 18:00:00],
      timezone: "America/Los_Angeles",
      checkin_note: "check-in 8:30",
      venue: "St. Patrick Hall, Sacred Heart Church",
      address: "Fresno, CA",
      capacity: 60,
      max_per_order: 4,
      price_note: "lunch included",
      ticket_label: "Retreat ticket",
      payment_methods: [:venmo, :cash],
      cash_instructions: "After Sunday Mass, or at check-in on March 20",
      code_prefix: "UNV",
      waitlist_enabled: true,
      questions: [
        %{"key" => "parish", "label" => "Parish", "required" => false},
        %{"key" => "needs", "label" => "Food allergies or access needs", "required" => false}
      ],
      theme: "marian",
      flyer_quote:
        "But we all beholding the glory of the Lord with open face, are transformed into the same image from glory to glory.",
      flyer_quote_ref: "2 Corinthians 3:18",
      mailing_list_label: "Email me about future retreats at Sacred Heart"
    }
  end
end
