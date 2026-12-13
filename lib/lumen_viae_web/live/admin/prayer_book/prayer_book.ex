defmodule LumenViaeWeb.Live.Admin.PrayerBook do
  @moduledoc """
  The Prayer Book in the console: its prayers, its topics, its orders of
  prayer with the four songs to Mary, and its novenas, a tab each
  (`?tab=topics`). Each opens on a page of its own
  (`LumenViaeWeb.Live.Admin.PrayerBook.Entry`).

  Until the book has been brought into the database it can be read only as
  it shipped, so the page offers to bring it in, once.
  """
  use LumenViaeWeb, :live_view

  alias LumenViae.Rosary
  alias LumenViaeWeb.Live.Admin.PrayerBook.Kinds

  @tabs [
    {"prayers", "Prayers"},
    {"topics", "Topics"},
    {"orders", "Orders"},
    {"novenas", "Novenas"}
  ]

  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:page_title, "Prayer Book") |> assign(:tabs, @tabs) |> load()}
  end

  def handle_params(params, _uri, socket) do
    tab = if params["tab"] in Enum.map(@tabs, &elem(&1, 0)), do: params["tab"], else: "prayers"
    {:noreply, socket |> assign(:tab, tab) |> assign(:q, String.trim(params["q"] || ""))}
  end

  def handle_event("search", %{"q" => q}, socket) do
    {:noreply, push_patch(socket, to: tab_path("prayers", q), replace: true)}
  end

  def handle_event("open_book", _params, socket) do
    socket =
      case Rosary.open_prayer_book(actor: socket.assigns.current_admin) do
        {:ok, %{"prayers" => prayers}} ->
          put_flash(socket, :info, "The book is in: #{prayers} prayers, ready to edit.")

        {:error, :already_open} ->
          put_flash(socket, :info, "The book was already in.")
      end

    {:noreply, load(socket)}
  end

  defp load(socket) do
    opts = [actor: socket.assigns.current_admin]
    topics = Rosary.list_book_chapters!(opts)

    socket
    |> assign(:open?, Rosary.prayer_book_open?(opts))
    |> assign(:prayers, Rosary.list_book_prayers!(opts))
    |> assign(:topics, topics)
    |> assign(:orders, Rosary.list_book_orders!(opts))
    |> assign(:songs, Rosary.list_book_antiphons!(opts))
    |> assign(:novenas, Rosary.list_book_novenas!(opts))
    |> assign(:topics_of, topics_of(topics))
  end

  # The topics each prayer is printed in, by the prayer's key.
  defp topics_of(topics) do
    Enum.group_by(
      for(
        topic <- topics,
        key <- topic.sections |> Enum.flat_map(& &1.prayer_ids) |> Enum.uniq(),
        do: {key, topic}
      ),
      &elem(&1, 0),
      &elem(&1, 1)
    )
  end

  @doc "A tab's address, with the search when there is one."
  def tab_path(tab, q \\ "")
  def tab_path("prayers", ""), do: "/admin/prayer-book"
  def tab_path("prayers", q), do: "/admin/prayer-book?" <> URI.encode_query(q: q)
  def tab_path(tab, _q), do: "/admin/prayer-book?tab=#{tab}"

  @doc "The prayers whose titles, key or search words hold every word searched for."
  def found(prayers, q) do
    words = q |> String.downcase() |> String.split()

    Enum.filter(prayers, fn prayer ->
      text =
        [prayer.key, prayer.title, prayer.latin_title, prayer.list_title | prayer.search_words]
        |> Enum.join(" ")
        |> String.downcase()

      Enum.all?(words, &String.contains?(text, &1))
    end)
  end

  defdelegate entry_path(slug, entry), to: Kinds
  defdelegate topic_name(topic), to: Kinds

  @doc false
  def topic_title(topics, key),
    do: Enum.find_value(topics, "", &if(&1.key == key, do: topic_name(&1)))

  @doc false
  def count(n, one), do: "#{n} #{if n == 1, do: one, else: one <> "s"}"
end
