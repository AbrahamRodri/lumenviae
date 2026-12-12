defmodule LumenViaeWeb.Live.Admin.PrayerBook.Kinds do
  @moduledoc """
  The five kinds of entry the Prayer Book's console pages edit, and how each
  reads, writes and shows: the `LumenViae.Rosary` functions for it and the
  fields its form offers. `LumenViaeWeb.Live.Admin.PrayerBook` lists them and
  `LumenViaeWeb.Live.Admin.PrayerBook.Entry` edits one.

  A field is `{name, type, label, hint}`. Its types: `:text` one line,
  `:area` a few, `:words` a prayer's, `:list` words parted by commas,
  `:check`, `:number`, and `:topic`, one of the topics.
  """

  alias LumenViae.Rosary

  @search {:search_words, :list, "Search words",
           "Other names people look for it by, parted by commas."}

  @place {:position, :number, "Place in the list", "Lowest first."}

  @doc "The kind an address names (`prayers`), as a map, or nil."
  def get("prayers") do
    %{
      slug: "prayers",
      noun: "prayer",
      list: &Rosary.list_book_prayers!/1,
      get: &Rosary.get_book_prayer!/2,
      form: &Rosary.form_to_update_book_prayer/2,
      new: &Rosary.form_to_create_book_prayer/1,
      delete: &Rosary.delete_book_prayer/2,
      fields: [
        {:title, :text, "Title", nil},
        {:english, :words, "English",
         "One line for each paragraph. Begin a line with ℣ or ℟ for a verse or a response; put a direction in [square brackets]."},
        {:latin, :words, "Latin",
         "Line for line with the English, blank lines included. Leave it empty when there is none."},
        {:latin_title, :text, "Latin title", nil},
        {:list_title, :text, "Short title", "For lists. Empty: the title."},
        {:english_name, :text, "English name",
         "Only for a prayer known by its Latin name (Memorare)."},
        {:note, :area, "Note", "When or how it is said, in one sentence."},
        {:origin, :area, "Where it comes from", nil},
        {:origin_credit, :check, "Print where it comes from at the foot of the page",
         "Yes when it credits an author, a book or a publisher. No for only a tradition and a century."},
        {:short_credit, :text, "Author, under the title", "Shorter than where it comes from."},
        @search
      ]
    }
  end

  def get("topics") do
    %{
      slug: "topics",
      noun: "topic",
      list: &Rosary.list_book_chapters!/1,
      get: &Rosary.get_book_chapter!/2,
      form: &Rosary.form_to_update_book_chapter/2,
      new: nil,
      delete: nil,
      fields: [
        {:topic, :text, "Name on the Prayers page", nil},
        {:title, :text, "Title in the book", nil},
        {:latin_title, :text, "Latin title", nil},
        {:numeral, :text, "Numeral", nil},
        {:note, :area, "Note", "The one line under the title."},
        @search
      ]
    }
  end

  def get("orders") do
    %{
      slug: "orders",
      noun: "order of prayer",
      list: &Rosary.list_book_orders!/1,
      get: &Rosary.get_book_order!/2,
      form: &Rosary.form_to_update_book_order/2,
      new: &Rosary.form_to_create_book_order/1,
      delete: &Rosary.delete_book_order/2,
      fields: [
        {:title, :text, "Title", nil},
        {:latin_title, :text, "Latin title", nil},
        {:occasion, :text, "When it is prayed", "A few words: On waking."},
        {:detail, :area, "What it is", "One plain sentence."},
        {:chapter_id, :topic, "Topic it is shown in", nil},
        {:closes_with_marian_antiphon, :check, "Ends with the season's song to Mary", nil},
        @search,
        @place
      ]
    }
  end

  def get("songs") do
    %{
      slug: "songs",
      noun: "song to Mary",
      list: &Rosary.list_book_antiphons!/1,
      get: &Rosary.get_book_antiphon!/2,
      form: &Rosary.form_to_update_book_antiphon/2,
      new: nil,
      delete: nil,
      fields: [
        {:title, :text, "Title", nil},
        {:latin_title, :text, "Latin title", nil},
        {:season, :text, "Season, as printed",
         "The apps work out the days themselves; this is only its name."}
      ]
    }
  end

  def get("novenas") do
    %{
      slug: "novenas",
      noun: "novena",
      list: &Rosary.list_book_novenas!/1,
      get: &Rosary.get_book_novena!/2,
      form: &Rosary.form_to_update_book_novena/2,
      new: nil,
      delete: &Rosary.delete_book_novena/2,
      fields: [
        {:title, :text, "Title", nil},
        {:list_title, :text, "Short title", "For lists. Empty: the title."},
        {:latin_title, :text, "Latin title", nil},
        {:detail, :area, "What it is", "One plain sentence, for its card."},
        {:note, :area, "Note", "Where the devotion comes from and how it is prayed."},
        {:origin, :area, "Where its words come from", nil},
        {:chapter_id, :topic, "Topic it is shown in", "The topic must hold its prayer."},
        @search,
        @place
      ]
    }
  end

  def get(_unknown), do: nil

  @doc "Where an entry is edited."
  def entry_path(slug, %{id: id}), do: "/admin/prayer-book/#{slug}/#{id}"

  @doc "A topic as the Prayers page names it."
  def topic_name(chapter), do: chapter.topic || chapter.title
end
