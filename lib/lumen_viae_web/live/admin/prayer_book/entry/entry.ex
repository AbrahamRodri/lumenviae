defmodule LumenViaeWeb.Live.Admin.PrayerBook.Entry do
  @moduledoc """
  One entry of the Prayer Book: a prayer, a topic, an order of prayer, a
  song to Mary or a novena, at `/admin/prayer-book/<kind>/<id>`, and a new
  prayer or order at `/new`. What each kind offers is
  `LumenViaeWeb.Live.Admin.PrayerBook.Kinds`.

  Beside the plain fields, some kinds hold lists kept in order: a topic's
  sections of prayers, an order's prayers (and the Angelus's in Eastertide)
  and a novena's chants. They are drafted here as `@lists`, changed by the
  buttons beside each item, and saved with the rest of the form. What is
  typed and not yet saved is `@draft`, which a save elsewhere on the page (a
  topic, a novena's words) leaves as it is.

  A novena's own words are saved a part at a time
  (`Rosary.reword_novena_part/3`), which changes the same words in its
  prayer. Adding or taking away its days is done by Claude's tools
  (docs/MCP.md), not here.
  """
  use LumenViaeWeb, :live_view

  alias LumenViae.Rosary
  alias LumenViae.Rosary.PrayerAudio
  alias LumenViaeWeb.Live.Admin.History
  alias LumenViaeWeb.Live.Admin.PrayerBook.Kinds

  @feasts [
    {"None: begin it on any day", ""},
    {"The same date every year", "fixed"},
    {"So many days from Easter", "easter"},
    {"The last Sunday of October", "last_sunday_of_october"},
    {"The Holy Name", "holy_name"}
  ]

  def mount(%{"kind" => slug} = params, _session, socket) do
    opts = [actor: socket.assigns.current_admin]
    kind = Kinds.get(slug) || raise LumenViaeWeb.NotFoundError
    if is_nil(params["id"]) and is_nil(kind.new), do: raise(LumenViaeWeb.NotFoundError)

    socket =
      socket
      |> assign(:kind, kind)
      |> assign(:feasts, @feasts)
      |> assign(:topics, Rosary.list_book_chapters!(opts))

    {:ok, assign_entry(socket, params["id"] && kind.get.(params["id"], opts))}
  end

  def handle_event("change", %{"_target" => ["add", index]} = params, socket) do
    case params["add"][index] do
      "" ->
        {:noreply, socket}

      key ->
        {:noreply,
         socket
         |> change_list(index, &%{&1 | ids: &1.ids ++ [key]})
         |> validate(params["entry"])}
    end
  end

  def handle_event("change", %{"entry" => params}, socket),
    do: {:noreply, validate(socket, params)}

  def handle_event("move", %{"list" => list, "at" => at, "by" => by}, socket) do
    {at, by} = {String.to_integer(at), String.to_integer(by)}

    {:noreply,
     change_list(socket, list, fn %{ids: ids} = list ->
       if (at + by) in 0..(length(ids) - 1)//1,
         do: %{list | ids: Enum.slide(ids, at, at + by)},
         else: list
     end)}
  end

  def handle_event("take_out", %{"list" => list, "at" => at}, socket) do
    at = String.to_integer(at)
    {:noreply, change_list(socket, list, &%{&1 | ids: List.delete_at(&1.ids, at)})}
  end

  def handle_event("add_list", _params, socket),
    do: {:noreply, update(socket, :lists, &(&1 ++ [list(:prayers, [], "")]))}

  def handle_event("drop_list", %{"list" => list}, socket),
    do: {:noreply, update(socket, :lists, &List.delete_at(&1, String.to_integer(list)))}

  def handle_event("save", params, socket) do
    socket = socket |> take_titles(params["entry"]) |> assign(:draft, params["entry"])

    case AshPhoenix.Form.submit(socket.assigns.form, params: params(socket, params["entry"])) do
      {:ok, entry} when is_nil(socket.assigns.entry) ->
        {:noreply,
         socket
         |> put_flash(:info, "#{entry.title} added.")
         |> push_navigate(to: Kinds.entry_path(socket.assigns.kind.slug, entry))}

      {:ok, entry} ->
        {:noreply, socket |> put_flash(:info, "Saved. The apps have it now.") |> reload(entry)}

      {:error, form} ->
        {:noreply,
         socket
         |> put_flash(:error, "Not saved: the reasons are on the page.")
         |> assign(:form, form)}
    end
  end

  def handle_event("reword", %{"part" => %{"id" => id, "text" => text} = part}, socket) do
    socket = draft_part(socket, part)
    input = %{part_id: id, text: unix_lines(text), title: part["title"]}

    case Rosary.reword_novena_part(socket.assigns.entry, input,
           actor: socket.assigns.current_admin
         ) do
      {:ok, entry} ->
        {:noreply,
         socket
         |> update(:part_drafts, &Map.delete(&1, id))
         |> put_flash(:info, "Saved, on every day it is said.")
         |> refresh(entry)}

      {:error, error} ->
        {:noreply, put_flash(socket, :error, "Not saved: " <> Rosary.error_summary(error))}
    end
  end

  def handle_event("draft_part", %{"part" => part}, socket),
    do: {:noreply, draft_part(socket, part)}

  def handle_event("put_in_topic", %{"place" => place}, socket) do
    with [topic_id, index] <- String.split(place, ":"),
         %{sections: sections} = topic <-
           Enum.find(socket.assigns.topics, &(to_string(&1.id) == topic_id)),
         %{title: section} <- Enum.at(sections, String.to_integer(index)) do
      arrange(socket, topic, section, "Added to #{Kinds.topic_name(topic)}.")
    else
      _nothing_chosen -> {:noreply, socket}
    end
  end

  def handle_event("take_from_topic", %{"topic" => id}, socket) do
    topic = Enum.find(socket.assigns.topics, &(to_string(&1.id) == id))
    arrange(socket, topic, nil, "Taken out of #{Kinds.topic_name(topic)}.")
  end

  def handle_event("delete", _params, %{assigns: %{kind: kind, entry: entry}} = socket) do
    case kind.delete.(entry, actor: socket.assigns.current_admin) do
      {:ok, _entry} ->
        {:noreply,
         socket
         |> put_flash(:info, "#{entry.title} deleted.")
         |> push_navigate(to: back(kind))}

      {:error, error} ->
        {:noreply, put_flash(socket, :error, "Not deleted: " <> Rosary.error_summary(error))}
    end
  end

  def handle_event("restore_version", %{"id" => version_id}, socket) do
    case History.restore(socket, socket.assigns.entry, version_id) do
      {:ok, entry} ->
        {:noreply, socket |> put_flash(:info, "Version restored") |> reload(entry)}

      {:error, message} ->
        {:noreply, put_flash(socket, :error, message)}
    end
  end

  defp arrange(socket, topic, section, message) do
    %{entry: entry, current_admin: admin} = socket.assigns

    # The topic as it is now, not as it was when this page was opened.
    topic = Rosary.get_book_chapter!(topic.id, actor: admin)

    case Rosary.arrange_book_prayer(topic, entry.key, section, actor: admin) do
      {:ok, _topic} ->
        {:noreply, socket |> put_flash(:info, message) |> refresh(entry)}

      {:error, error} ->
        {:noreply, put_flash(socket, :error, "Not saved: " <> Rosary.error_summary(error))}
    end
  end

  defp reload(socket, entry) do
    opts = [actor: socket.assigns.current_admin]

    socket
    |> assign(:topics, Rosary.list_book_chapters!(opts))
    |> assign_entry(socket.assigns.kind.get.(entry.id, opts))
  end

  # After a save that was not the form's: the page as it now stands, with
  # what is typed in the form kept.
  defp refresh(%{assigns: %{draft: draft, lists: lists, part_drafts: parts}} = socket, entry) do
    socket = socket |> reload(entry) |> assign(lists: lists, part_drafts: parts)
    if draft, do: validate(socket, draft), else: socket
  end

  defp draft_part(socket, %{"id" => id} = part),
    do: update(socket, :part_drafts, &Map.put(&1, id, part))

  defp assign_entry(%{assigns: %{kind: kind, current_admin: admin}} = socket, entry) do
    opts = [actor: admin]
    form_opts = [as: "entry", forms: [auto?: false]] ++ opts
    form = if entry, do: kind.form.(entry, form_opts), else: kind.new.(form_opts)
    prayers = for prayer <- Rosary.list_book_prayers!(opts), do: {prayer.title, prayer.key}

    socket =
      socket
      |> assign(entry: entry, draft: nil, part_drafts: %{})
      |> assign(:page_title, if(entry, do: entry.title, else: "New #{kind.noun}"))
      |> assign(:form, to_form(form))
      |> assign(:lists, lists(kind.slug, entry))
      |> assign(:options, %{
        prayers: Enum.sort(prayers),
        chants: if(kind.slug == "novenas", do: chants(opts), else: [])
      })
      |> assign(:orders, Rosary.list_book_orders!(opts))
      |> assign(:novenas, Rosary.list_book_novenas!(opts))

    if entry, do: History.assign_history(socket, entry), else: socket
  end

  defp chants(opts) do
    %{chants: chants} = Rosary.get_chant_library!(opts ++ [load: [:chants]])
    chants |> Enum.map(&{&1.latin_title, &1.id}) |> Enum.sort()
  end

  ## The lists kept in order

  defp lists("topics", entry),
    do: for(section <- entry.sections, do: list(:prayers, section.prayer_ids, section.title))

  defp lists("orders", nil), do: [list(:prayers, [], nil)]

  defp lists("orders", %{in_eastertide: nil} = entry), do: [list(:prayers, entry.prayer_ids, nil)]

  defp lists("orders", %{in_eastertide: easter} = entry),
    do: [list(:prayers, entry.prayer_ids, nil), list(:prayers, easter.prayer_ids, easter.title)]

  defp lists("novenas", entry), do: [list(:chants, entry.chant_ids, nil)]
  defp lists(_kind, _entry), do: []

  defp list(of, ids, title), do: %{of: of, ids: ids, title: title}

  defp change_list(socket, index, fun),
    do: update(socket, :lists, &List.update_at(&1, String.to_integer(index), fun))

  defp take_titles(socket, %{"list_titles" => titles}) do
    update(socket, :lists, fn lists ->
      for {list, index} <- Enum.with_index(lists),
          do: %{list | title: titles[to_string(index)] || list.title}
    end)
  end

  defp take_titles(socket, _params), do: socket

  ## The form's params, as the action takes them

  defp validate(socket, params) do
    socket = socket |> take_titles(params) |> assign(:draft, params)

    form = AshPhoenix.Form.validate(socket.assigns.form, params(socket, params), errors: false)
    assign(socket, :form, form)
  end

  defp params(%{assigns: %{kind: kind, lists: lists, entry: entry}}, params) do
    params
    |> Map.drop(~w(list_titles day_titles))
    |> Map.new(fn {field, value} -> {field, value(field, value)} end)
    |> Map.merge(held(kind.slug, lists, entry, params))
  end

  defp value("search_words", words) when is_binary(words),
    do: words |> String.split(",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

  defp value("feast", %{"kind" => ""}), do: nil
  defp value("feast", %{"kind" => "fixed"} = feast), do: Map.take(feast, ~w(kind month day))

  defp value("feast", %{"kind" => "easter"} = feast),
    do: Map.take(feast, ~w(kind days_from_easter))

  defp value("feast", %{"kind" => kind}), do: %{"kind" => kind}
  defp value(_field, value) when is_binary(value), do: unix_lines(value)
  defp value(_field, value), do: value

  defp held("topics", lists, _entry, _params),
    do: %{"sections" => for(list <- lists, do: %{title: list.title, prayer_ids: list.ids})}

  defp held("orders", [said | eastertide], _entry, _params) do
    easter = for list <- eastertide, do: %{title: list.title, prayer_ids: list.ids}
    %{"prayer_ids" => said.ids, "in_eastertide" => List.first(easter)}
  end

  defp held("novenas", [chants], entry, params) do
    titles = params["day_titles"] || %{}

    %{
      "chant_ids" => chants.ids,
      "days" =>
        for(day <- entry.days, do: %{day | title: titles[to_string(day.number)] || day.title})
    }
  end

  defp held(_kind, _lists, _entry, _params), do: %{}

  # A browser may send a text area's lines with a carriage return, which
  # would break the English and Latin's pairing.
  defp unix_lines(text), do: String.replace(text, "\r\n", "\n")

  ## What the page draws

  @doc false
  def back(%{slug: "prayers"}), do: "/admin/prayer-book"
  def back(%{slug: "songs"}), do: "/admin/prayer-book?tab=orders"
  def back(%{slug: slug}), do: "/admin/prayer-book?tab=#{slug}"

  @doc false
  def shown(value) when is_list(value), do: Enum.join(value, ", ")
  def shown(value), do: value || ""

  @doc "What is wrong with the whole book rather than one field."
  def problems(form),
    do: for({:base, error} <- form.errors, do: LumenViaeWeb.CoreComponents.translate_error(error))

  @doc "An item's name in a list, or its id when the book no longer has it."
  def name(options, id), do: Enum.find_value(options, id, fn {name, at} -> at == id && name end)

  @doc false
  def feast(form) do
    case form[:feast].value do
      nil ->
        %{}

      %{"kind" => _} = params ->
        params

      feast ->
        feast |> Map.from_struct() |> Map.new(fn {key, value} -> {to_string(key), value} end)
    end
  end

  @doc "The novena's own words, each once, with the days that say them."
  def own_parts(novena) do
    said = for day <- novena.days, part <- day.parts, part.text, do: {part, day.number}

    said
    |> Enum.group_by(fn {part, _day} -> part.id end)
    |> Enum.map(fn {_id, [{part, first} | _] = days} ->
      %{part: part, first: first, days: Enum.map(days, &elem(&1, 1))}
    end)
    |> Enum.sort_by(&{&1.first, &1.part.id})
  end

  @doc false
  def said_on([day]), do: "Day #{day}"
  def said_on(days), do: "Days #{Enum.join(days, ", ")}"

  @doc "The novena whose words a prayer holds, or nil."
  def twin_of(novenas, prayer), do: Enum.find(novenas, &(&1.prayer_id == prayer.key))

  @doc "The topics a prayer is printed in, each with its section's name."
  def printed_in(topics, prayer) do
    for topic <- topics, section <- topic.sections, prayer.key in section.prayer_ids do
      {topic, section.title}
    end
  end

  @doc "The orders that say a prayer."
  def said_in(orders, prayer) do
    Enum.filter(orders, fn order ->
      prayer.key in order.prayer_ids or
        prayer.key in ((order.in_eastertide && order.in_eastertide.prayer_ids) || [])
    end)
  end

  @doc "Whether the prayer is recorded, so a new word is not yet spoken."
  def recorded?(prayer), do: Enum.any?(PrayerAudio.book(), &(&1.name == prayer.key))

  defdelegate topic_name(topic), to: Kinds
  defdelegate entry_path(slug, entry), to: Kinds
end
