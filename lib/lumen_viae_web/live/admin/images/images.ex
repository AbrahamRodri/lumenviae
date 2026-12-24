defmodule LumenViaeWeb.Live.Admin.Images do
  @moduledoc """
  Every painting the server serves, on one page, to look through and take
  down the ones that do not belong: each meditation set's painting, each
  author's portrait, each mystery's painting, each category card, and the
  apps' own paintings (the library), which have a page each
  (`LumenViaeWeb.Live.Admin.Images.Painting`) for their picture, credit and
  what they are shown with.

  Find better marks a painting that stays in use as one to replace
  (`Rosary.mark_artwork_to_replace/3`); the To replace filter lists the
  marked ones, and so does the admin MCP's `list_paintings_to_replace`.
  Uploading a new painting clears the mark by itself.

  Removing one (`Rosary.remove_artwork/3`) clears the record's painting
  and keeps it under Removed, at the foot of the page, where Restore puts
  it back exactly as it was (`Rosary.restore_artwork/2`). Nothing is
  deleted from S3, so a removal is never final. The apps fall back as
  they do for a record that never had a painting: a set to its author's
  portrait or its mysteries' painting, a mystery or a card to the one the
  app carries.
  """
  use LumenViaeWeb, :live_view

  alias LumenViae.CentralTime
  alias LumenViae.Rosary
  alias LumenViae.Rosary.PaintingSubjects

  @kinds [
    {"meditation_set", "Meditation sets"},
    {"author", "Author portraits"},
    {"mystery", "Mysteries"},
    {"category_card", "Category cards"},
    {"painting", "App paintings"}
  ]

  # The filter for the paintings marked as ones to find a better image for.
  @to_replace "to_replace"

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Images")
     |> assign(:kinds, @kinds)
     |> load()}
  end

  def handle_params(params, _uri, socket) do
    kind =
      if params["kind"] in [@to_replace | Enum.map(@kinds, &elem(&1, 0))], do: params["kind"]

    {:noreply, socket |> assign(:kind, kind) |> assign(:q, String.trim(params["q"] || ""))}
  end

  def handle_event("search", %{"q" => q}, socket) do
    {:noreply, push_patch(socket, to: list_path(socket.assigns.kind, q), replace: true)}
  end

  def handle_event("remove", %{"kind" => kind, "id" => id}, socket) do
    painting = find(socket, kind, id)

    case painting && Rosary.remove_artwork(kind, painting.id, actor: socket.assigns.current_admin) do
      {:ok, _removed} ->
        {:noreply,
         socket
         |> load()
         |> put_flash(
           :info,
           "Took down the painting on #{painting.label}. It is under Removed if you want it back."
         )}

      nil ->
        {:noreply, socket |> load() |> put_flash(:error, "That painting is no longer there.")}

      {:error, error} ->
        {:noreply,
         put_flash(socket, :error, "Could not remove it: " <> Rosary.error_summary(error))}
    end
  end

  def handle_event("mark_to_replace", %{"kind" => kind, "id" => id}, socket) do
    painting = find(socket, kind, id)

    case painting &&
           Rosary.mark_artwork_to_replace(kind, painting.id, actor: socket.assigns.current_admin) do
      {:ok, _mark} ->
        {:noreply,
         socket
         |> load()
         |> put_flash(
           :info,
           "Marked the painting on #{painting.label} to find a better one. It stays in use until then."
         )}

      nil ->
        {:noreply, socket |> load() |> put_flash(:error, "That painting is no longer there.")}

      {:error, error} ->
        {:noreply,
         put_flash(socket, :error, "Could not mark it: " <> Rosary.error_summary(error))}
    end
  end

  def handle_event("unmark_to_replace", %{"kind" => kind, "id" => id}, socket) do
    painting = find(socket, kind, id)
    mark = painting && painting.to_replace

    case mark && Rosary.unmark_artwork_to_replace(mark, actor: socket.assigns.current_admin) do
      :ok ->
        {:noreply,
         socket |> load() |> put_flash(:info, "Kept the painting on #{painting.label} as it is.")}

      nil ->
        {:noreply, load(socket)}

      {:error, error} ->
        {:noreply,
         put_flash(socket, :error, "Could not unmark it: " <> Rosary.error_summary(error))}
    end
  end

  def handle_event("restore", %{"id" => id}, socket) do
    removed = Enum.find(socket.assigns.removed, &(to_string(&1.id) == id))

    case removed && Rosary.restore_artwork(removed, actor: socket.assigns.current_admin) do
      :ok ->
        {:noreply,
         socket |> load() |> put_flash(:info, "Put the painting back on #{removed.label}.")}

      nil ->
        {:noreply, socket |> load() |> put_flash(:error, "That removal is no longer there.")}

      {:error, error} ->
        {:noreply,
         put_flash(socket, :error, "Could not restore it: " <> Rosary.error_summary(error))}
    end
  end

  defp find(socket, kind, id),
    do: Enum.find(socket.assigns.paintings, &(&1.kind == kind and to_string(&1.id) == id))

  # A painting added by name and not uploaded yet is in use nowhere, so it
  # is counted apart, or it would be lost.
  defp load(socket) do
    actor = socket.assigns.current_admin

    socket
    |> assign(:subject_labels, PaintingSubjects.labels())
    |> assign(:paintings, Rosary.paintings_in_use(actor: actor))
    |> assign(
      :without_picture,
      Enum.filter(Rosary.list_library_paintings!(actor: actor), &(&1.image_key in [nil, ""]))
    )
    |> assign(:removed, Rosary.list_removed_artwork!(actor: actor))
  end

  @doc "The page's address for a kind and a search, each left out when empty."
  def list_path(kind, q) do
    case Enum.reject([kind: kind, q: q], fn {_key, value} -> value in [nil, ""] end) do
      [] -> "/admin/images"
      params -> "/admin/images?" <> URI.encode_query(params)
    end
  end

  @doc "The paintings of a kind whose name, credit or place holds every word searched for."
  def shown(paintings, kind, q \\ "", labels \\ PaintingSubjects.labels()) do
    words = q |> String.downcase() |> String.split()

    Enum.filter(paintings, fn painting ->
      in_filter?(painting, kind) and
        (words == [] or Enum.all?(words, &String.contains?(searchable(painting, labels), &1)))
    end)
  end

  defp in_filter?(_painting, nil), do: true
  defp in_filter?(painting, @to_replace), do: painting.to_replace != nil
  defp in_filter?(painting, kind), do: painting.kind == kind

  @doc false
  def to_replace_filter, do: @to_replace

  defp searchable(painting, labels) do
    String.downcase(
      Enum.join([painting.label, credit(painting.record), where_shown(painting, labels)], " ")
    )
  end

  @doc false
  def count(paintings, kind), do: Enum.count(paintings, &in_filter?(&1, kind))

  @doc false
  def kind_name(kind) do
    case List.keyfind(@kinds, kind, 0) do
      {^kind, name} ->
        name |> String.trim_trailing("s") |> String.replace("Author portrait", "Portrait")

      nil ->
        kind
    end
  end

  @doc "Where the painting shows, in a line. `labels` is `PaintingSubjects.labels/0`."
  def where_shown(%{kind: "painting", subjects: [subject]}, labels),
    do: Map.get(labels, subject, subject)

  def where_shown(%{kind: "painting", subjects: [first | rest]}, labels),
    do: "#{Map.get(labels, first, first)} and #{length(rest)} more"

  def where_shown(painting, _labels), do: where_shown(painting)

  defp where_shown(%{kind: "meditation_set", visible?: true}),
    do: "The set's tile and page, in the apps and on the site"

  defp where_shown(%{kind: "meditation_set"}), do: "A hidden set: the public does not see it yet"

  defp where_shown(%{kind: "author", set_count: n}),
    do:
      "Stands in for the painting of #{n} #{if n == 1, do: "set", else: "sets"} without one of their own"

  defp where_shown(%{kind: "mystery"}), do: "The mystery's painting in the content document"
  defp where_shown(%{kind: "category_card"}), do: "The category's card on Home"

  defp where_shown(%{kind: "painting", subjects: []}),
    do: "Nothing is set to show it; the app may still ask for it by name"

  @doc "What the record shows once its painting is taken down."
  def fallback("meditation_set"), do: "its author's portrait, or its mysteries' painting"
  def fallback("author"), do: "each set's own painting, or its mysteries' painting"
  def fallback(_kind), do: "the painting the apps carry"

  @doc "The painting's credit: title, artist and year, as far as they are known."
  def credit(record) do
    [record.image_title, record.image_artist, record.image_year]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.join(" · ")
  end

  @doc "The crop's focus, as CSS."
  def focus(record),
    do: "object-position: #{record.image_focal_x * 100}% #{record.image_focal_y * 100}%"

  @doc "The console page that edits the record."
  def edit_path(%{kind: "meditation_set", id: id}), do: "/admin/meditation-sets/#{id}/edit"
  def edit_path(%{kind: "author", id: id}), do: "/admin/authors/#{id}/edit"
  def edit_path(%{kind: "mystery", id: id}), do: "/admin/mysteries/#{id}/edit"
  def edit_path(%{kind: "category_card", category: slug}), do: "/admin/mysteries/cards/#{slug}"
  def edit_path(%{kind: "painting", id: id}), do: "/admin/images/paintings/#{id}"

  @doc "A removed painting's picture: its narrowest variant, else the original."
  def removed_thumb(removed) do
    case Rosary.artwork_variant_urls(removed) do
      [{_width, url} | _] -> url
      [] -> Rosary.artwork_url(removed)
    end
  end

  @doc false
  def removed_when(removed), do: CentralTime.format_short(removed.inserted_at)
end
