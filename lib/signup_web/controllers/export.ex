defmodule SignupWeb.Organizer.Export do
  @moduledoc "The registrations CSV, built as a string. See `SignupWeb.Organizer.ExportController`."

  alias SignupWeb.Format

  def csv(event, registrations) do
    questions = event.questions

    header =
      ~w(code status payment first_name last_name email phone tickets amount registered source mailing_list paid_by checked_in) ++
        Enum.map(questions, & &1["label"])

    rows =
      for r <- Enum.sort_by(registrations, & &1.inserted_at, DateTime) do
        c = r.contact

        [
          r.code,
          to_string(r.status),
          Format.method_name(r.payment_method),
          c.first_name,
          c.last_name,
          to_string(c.email || ""),
          c.phone,
          r.quantity,
          Format.money(r.amount_cents),
          stamp(r.inserted_at, event),
          r.source,
          if(c.marketing_opt_in_at && is_nil(c.unsubscribed_at), do: "yes", else: "no"),
          r.paid_by,
          stamp(r.checked_in_at, event)
        ] ++ Enum.map(questions, &r.answers[&1["key"]])
      end

    Enum.map_join([header | rows], "", &line/1)
  end

  defp stamp(nil, _event), do: nil

  defp stamp(moment, event) do
    moment |> Signup.Clock.local(event.timezone) |> Calendar.strftime("%Y-%m-%d %H:%M")
  end

  defp line(cells), do: Enum.map_join(cells, ",", &cell/1) <> "\r\n"

  # Quoted when it must be, and anything a spreadsheet could run as a
  # formula neutralised with a leading apostrophe: a cell opening with
  # = @ tab or CR, or with + or - followed by more than a phone number's
  # digits, spaces, dots, dashes and brackets.
  defp cell(nil), do: ""

  defp cell(value) do
    text = to_string(value)

    text =
      if String.match?(text, ~r/^([=@\t\r]|[+\-](?![\d\s().\-]*$))/), do: "'" <> text, else: text

    if String.contains?(text, [",", "\"", "\n", "\r"]),
      do: "\"" <> String.replace(text, "\"", "\"\"") <> "\"",
      else: text
  end
end
