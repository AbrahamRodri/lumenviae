defmodule LumenViaeWeb.Live.Meditations.List do
  use LumenViaeWeb, :live_view
  import LumenViaeWeb.Live.Meditations.List.FiltersPanel
  import LumenViaeWeb.Live.Meditations.List.Row
  alias LumenViae.Rosary.Categories
  alias LumenViaeWeb.Live.Meditations.Filtering
  alias LumenViae.Rosary

  @sort_options ~w(mystery newest oldest updated author title)
  @default_sort "mystery"

  # Archived meditations are out of circulation by definition, so the list
  # starts on the ones that are actually in play. The archive is one click
  # away in the Status filter and in the metric row above the table.
  @status_options ~w(active archived all)
  @default_status "active"

  # Rows a page. The whole library in one table is a scroll nobody finishes;
  # the filters and the search are how a row is found.
  @per_page 50

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Meditations")
     |> assign(:expanded_meditation_id, nil)
     |> assign(:selected_ids, MapSet.new())
     |> assign(:mystery_categories, Categories.options())
     |> load_data()}
  end

  # Filters live in the URL so dashboard health links and reloads land on the
  # same filtered view (see ARCHITECTURE.md "URL as Source of Truth").
  def handle_params(params, _uri, socket) do
    {:noreply,
     socket
     |> assign(:filters, parse_filters(params))
     |> assign(:page, max(parse_int(params["page"]) || 1, 1))
     |> assign(:selected_ids, MapSet.new())
     |> apply_filters()}
  end

  def handle_event("update_filters", params, socket) do
    {:noreply, push_patch(socket, to: ~p"/admin/meditations?#{filter_query_params(params)}")}
  end

  def handle_event("clear_filters", _params, socket) do
    {:noreply, push_patch(socket, to: ~p"/admin/meditations")}
  end

  def handle_event("toggle_meditation", %{"id" => id}, socket) do
    meditation_id = String.to_integer(id)

    expanded_id =
      if socket.assigns.expanded_meditation_id == meditation_id, do: nil, else: meditation_id

    {:noreply, assign(socket, :expanded_meditation_id, expanded_id)}
  end

  def handle_event("toggle_selected", %{"id" => id}, socket) do
    meditation_id = String.to_integer(id)
    selected = socket.assigns.selected_ids

    selected =
      if MapSet.member?(selected, meditation_id) do
        MapSet.delete(selected, meditation_id)
      else
        MapSet.put(selected, meditation_id)
      end

    {:noreply, assign(socket, :selected_ids, selected)}
  end

  def handle_event("select_all_shown", _params, socket) do
    ids = MapSet.new(socket.assigns.filtered_meditations, & &1.id)
    {:noreply, assign(socket, :selected_ids, ids)}
  end

  def handle_event("clear_selection", _params, socket) do
    {:noreply, assign(socket, :selected_ids, MapSet.new())}
  end

  def handle_event("bulk_archive", _params, socket) do
    bulk_set_archived(socket, :archive)
  end

  def handle_event("bulk_unarchive", _params, socket) do
    bulk_set_archived(socket, :unarchive)
  end

  def handle_event("bulk_delete", _params, socket) do
    selected = socket.assigns.selected_ids

    count =
      socket.assigns.meditations
      |> Enum.filter(&MapSet.member?(selected, &1.id))
      |> Enum.count(fn meditation ->
        match?(
          {:ok, _},
          Rosary.delete_meditation(meditation, actor: socket.assigns.current_admin)
        )
      end)

    {:noreply,
     socket
     |> put_flash(:info, "#{count} #{pluralize_meditation(count)} permanently deleted.")
     |> assign(:selected_ids, MapSet.new())
     |> assign(:expanded_meditation_id, nil)
     |> reload()}
  end

  def handle_event("archive_meditation", %{"id" => id}, socket) do
    set_archived(
      socket,
      id,
      &Rosary.archive_meditation/2,
      "Meditation archived. It is hidden from the public site, along with any set containing it, " <>
        "and has left this list - switch Status to Archived to see it."
    )
  end

  def handle_event("unarchive_meditation", %{"id" => id}, socket) do
    set_archived(
      socket,
      id,
      &Rosary.unarchive_meditation/2,
      "Meditation restored and visible to the public again."
    )
  end

  def handle_event("delete_meditation", %{"id" => id}, socket) do
    meditation =
      Rosary.get_meditation!(String.to_integer(id), actor: socket.assigns.current_admin)

    case Rosary.delete_meditation(meditation, actor: socket.assigns.current_admin) do
      {:ok, _meditation} ->
        {:noreply,
         socket
         |> put_flash(:info, "Meditation deleted successfully")
         |> assign(:expanded_meditation_id, nil)
         |> reload()}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Failed to delete meditation")}
    end
  end

  defp load_data(socket) do
    meditations = Rosary.list_meditations_with_sets!(actor: socket.assigns.current_admin)

    socket
    |> assign(:meditations, meditations)
    |> assign(:available_authors, Filtering.available_authors(meditations))
    |> assign(:mysteries, Rosary.list_mysteries!(actor: socket.assigns.current_admin))
    |> assign(:meditation_sets, Rosary.list_meditation_sets!(actor: socket.assigns.current_admin))
    |> assign(:summary, summarize(meditations))
  end

  defp summarize(meditations) do
    {archived, active} = Enum.split_with(meditations, & &1.archived_at)

    %{
      total: length(meditations),
      active: length(active),
      archived: length(archived),
      missing_audio: Enum.count(active, &(&1.audio_url in [nil, ""])),
      unassigned: Enum.count(active, &(&1.meditation_sets == []))
    }
  end

  defp reload(socket) do
    socket = load_data(socket)
    existing_ids = MapSet.new(socket.assigns.meditations, & &1.id)

    socket
    |> update(:selected_ids, &MapSet.intersection(&1, existing_ids))
    |> apply_filters()
  end

  defp apply_filters(socket) do
    filters = socket.assigns.filters

    filtered =
      socket.assigns.meditations
      |> Filtering.filter_meditations(%{
        query: filters.query,
        category: filters.category,
        mystery_id: filters.mystery,
        author: filters.author,
        audio: audio_filter(filters.audio, socket.assigns.current_admin),
        status: filters.status,
        set_id: filters.set
      })
      |> Filtering.sort_meditations(filters.sort)

    page_count = max(ceil(length(filtered) / @per_page), 1)
    page = min(socket.assigns[:page] || 1, page_count)

    socket
    |> assign(:filtered_meditations, filtered)
    |> assign(:page, page)
    |> assign(:page_count, page_count)
    |> assign(:page_meditations, Enum.slice(filtered, (page - 1) * @per_page, @per_page))
  end

  @doc "The list's address for these filters on a page, defaults left out."
  def page_path(filters, page) do
    query =
      filter_query_params(%{
        "q" => filters.query,
        "category" => filters.category,
        "mystery" => filters.mystery,
        "author" => filters.author,
        "audio" => filters.audio,
        "status" => filters.status,
        "set" => if(filters.set == :none, do: "none", else: filters.set),
        "sort" => filters.sort
      }) ++ if(page > 1, do: [page: page], else: [])

    ~p"/admin/meditations?#{query}"
  end

  @doc "Which rows a page shows, as \"51-100\"."
  def page_range(page, filtered) do
    first = (page - 1) * @per_page + 1
    "#{first}-#{min(first + @per_page - 1, length(filtered))}"
  end

  defp audio_filter("missing_voice", actor) do
    {:missing_voice, MapSet.new(Rosary.meditation_ids_missing_a_voice(actor: actor))}
  end

  defp audio_filter(audio, _actor), do: audio

  defp parse_filters(params) do
    %{
      query: String.trim(params["q"] || ""),
      category: Filtering.blank_to_nil(params["category"]),
      mystery: parse_int(params["mystery"]),
      author: Filtering.blank_to_nil(params["author"]),
      audio: allowed(params["audio"], ~w(with without missing_voice)),
      status: allowed(params["status"], @status_options) || @default_status,
      set: parse_set(params["set"]),
      sort: allowed(params["sort"], @sort_options) || @default_sort
    }
  end

  defp filter_query_params(params) do
    [
      q: String.trim(params["q"] || ""),
      category: params["category"],
      mystery: params["mystery"],
      author: params["author"],
      audio: params["audio"],
      status: params["status"],
      set: params["set"],
      sort: params["sort"]
    ]
    |> Enum.reject(fn {key, value} ->
      value in [nil, ""] or (key == :sort and value == @default_sort) or
        (key == :status and value == @default_status)
    end)
  end

  defp parse_int(nil), do: nil

  defp parse_int(value) do
    case Integer.parse(value) do
      {int, ""} -> int
      _ -> nil
    end
  end

  defp parse_set("none"), do: :none
  defp parse_set(value), do: parse_int(value)

  defp set_archived(socket, id, archive_fun, success_message) do
    meditation =
      Rosary.get_meditation!(String.to_integer(id), actor: socket.assigns.current_admin)

    case archive_fun.(meditation, actor: socket.assigns.current_admin) do
      {:ok, _meditation} ->
        {:noreply,
         socket
         |> put_flash(:info, success_message)
         |> reload()}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, "Failed to update meditation")}
    end
  end

  defp bulk_set_archived(socket, mode) do
    selected = socket.assigns.selected_ids

    {fun, wanted?} =
      case mode do
        :archive -> {&Rosary.archive_meditation/2, &is_nil(&1.archived_at)}
        :unarchive -> {&Rosary.unarchive_meditation/2, &(not is_nil(&1.archived_at))}
      end

    count =
      socket.assigns.meditations
      |> Enum.filter(&MapSet.member?(selected, &1.id))
      |> Enum.filter(wanted?)
      |> Enum.count(fn meditation ->
        match?({:ok, _}, fun.(meditation, actor: socket.assigns.current_admin))
      end)

    verb = if mode == :archive, do: "archived", else: "restored"

    {:noreply,
     socket
     |> put_flash(:info, "#{count} #{pluralize_meditation(count)} #{verb}.")
     |> assign(:selected_ids, MapSet.new())
     |> reload()}
  end

  defp pluralize_meditation(1), do: "meditation"
  defp pluralize_meditation(_), do: "meditations"

  defp allowed(value, options) do
    if value in options, do: value
  end

  def filters_applied?(filters) do
    filters.query != "" or filters.category != nil or filters.mystery != nil or
      filters.author != nil or filters.audio != nil or filters.status != @default_status or
      filters.set != nil or filters.sort != @default_sort
  end
end
