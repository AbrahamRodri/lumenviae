defmodule LumenViaeWeb.Live.Admin.Images do
  @moduledoc """
  Every painting the server serves, on one page, to look through and take
  down the ones that do not belong: each meditation set's painting, each
  author's portrait, each mystery's painting and each category card.

  Removing one (`Rosary.remove_artwork/3`) clears the record's painting
  and keeps it under Removed, at the foot of the page, where Restore puts
  it back exactly as it was (`Rosary.restore_artwork/2`). Nothing is
  deleted from S3, so a removal is never final. The apps fall back as
  they do for a record that never had a painting: a set to its author's
  portrait or its mysteries' painting, a mystery or a card to the one the
  app carries.

  The paintings the apps and the website bundle are not here: they are
  files in their repositories.
  """
  use LumenViaeWeb, :live_view

  alias LumenViae.CentralTime
  alias LumenViae.Rosary

  @kinds [
    {"meditation_set", "Meditation sets"},
    {"author", "Author portraits"},
    {"mystery", "Mysteries"},
    {"category_card", "Category cards"}
  ]

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Images")
     |> assign(:kinds, @kinds)
     |> load()}
  end

  def handle_params(params, _uri, socket) do
    kind = if params["kind"] in Enum.map(@kinds, &elem(&1, 0)), do: params["kind"]
    {:noreply, assign(socket, :kind, kind)}
  end

  def handle_event("remove", %{"kind" => kind, "id" => id}, socket) do
    painting = Enum.find(socket.assigns.paintings, &(&1.kind == kind and to_string(&1.id) == id))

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

  defp load(socket) do
    actor = socket.assigns.current_admin

    socket
    |> assign(:paintings, Rosary.paintings_in_use(actor: actor))
    |> assign(:removed, Rosary.list_removed_artwork!(actor: actor))
  end

  @doc false
  def shown(paintings, nil), do: paintings
  def shown(paintings, kind), do: Enum.filter(paintings, &(&1.kind == kind))

  @doc false
  def count(paintings, kind), do: Enum.count(paintings, &(&1.kind == kind))

  @doc false
  def kind_name(kind) do
    case List.keyfind(@kinds, kind, 0) do
      {^kind, name} ->
        name |> String.trim_trailing("s") |> String.replace("Author portrait", "Portrait")

      nil ->
        kind
    end
  end

  @doc "Where the painting shows, in a line."
  def where_shown(%{kind: "meditation_set", visible?: true}),
    do: "The set's tile and page, in the apps and on the site"

  def where_shown(%{kind: "meditation_set"}), do: "A hidden set: the public does not see it yet"

  def where_shown(%{kind: "author", set_count: n}),
    do:
      "Stands in for the painting of #{n} #{if n == 1, do: "set", else: "sets"} without one of their own"

  def where_shown(%{kind: "mystery"}), do: "The mystery's painting in the content document"
  def where_shown(%{kind: "category_card"}), do: "The category's card on Home"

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
