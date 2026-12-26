defmodule LumenViae.Rosary do
  @moduledoc """
  The Rosary domain: the single public entry point to everything about
  mysteries, meditations, meditation sets, narrations, authors,
  completions and the other counts of what is prayed and read.

  Everything outside the domain - LiveViews, controllers, mix tasks, the
  release module, the curation services, the GraphQL schema - talks to
  this module and only this module. It is an `Ash.Domain`, and its public
  functions are mostly the code interface defined in the `resources` block:
  one function per action, named for what it does rather than for the
  resource it runs on (`create_meditation/1`, `list_visible_meditation_sets!/0`).

  ## The resources

    * `LumenViae.Rosary.Mystery`
    * `LumenViae.Rosary.Meditation`
    * `LumenViae.Rosary.MeditationSet`
    * `LumenViae.Rosary.SetMembership`
    * `LumenViae.Rosary.Narration`
    * `LumenViae.Rosary.Author`
    * `LumenViae.Rosary.Completion`
    * `LumenViae.Rosary.CategoryCard`
    * `LumenViae.Rosary.Painting` and `LumenViae.Rosary.PaintingAssignment`
    * `LumenViae.Rosary.BookPrayer`, `LumenViae.Rosary.BookChapter`,
      `LumenViae.Rosary.BookOrder`, `LumenViae.Rosary.BookAntiphon` and
      `LumenViae.Rosary.BookNovena`, the Prayer Book's entries, and
      `LumenViae.Rosary.LibraryEdition`, its version and date
    * `LumenViae.Rosary.RemovedArtwork` and `LumenViae.Rosary.ArtworkToReplace`
    * `LumenViae.Rosary.DevotionTally`
    * `LumenViae.Rosary.PageViewTally`

  plus twelve with no table, `LumenViae.Rosary.NarrationVoice`,
  `LumenViae.Rosary.SpokenRosary`, `LumenViae.Rosary.RosaryContent`,
  `LumenViae.Rosary.RosaryScript`, `LumenViae.Rosary.PrayerBook`,
  `LumenViae.Rosary.ChantLibrary`, `LumenViae.Rosary.Consecration`,
  `LumenViae.Rosary.TrueDevotion`, `LumenViae.Rosary.CarloAcutis`,
  `LumenViae.Rosary.MarianLibrary`, `LumenViae.Rosary.SpiritualReading` and
  `LumenViae.Rosary.PaintingLibrary`, which give the APIs the configured
  voices, the spoken Rosary, the Rosary's words, one Rosary's script, the Prayer Book, the Chant Library,
  the 33-day Consecration, the book True Devotion, St. Carlo Acutis's page,
  the Marian Library, the Spiritual Reading catalogue and the apps'
  paintings.

  Nothing outside `lib/lumen_viae/rosary/` names a resource, calls `Ash`
  on one, or touches the Repo for Rosary data; `test/lumen_viae/rosary/context_rules_test.exs`
  fails the build if something does. The value modules (`Categories`,
  `Labels`, `Artwork`, `Voices`, `PrayerAudio`, `Content`, `Library`,
  `CompletionForms`, `DevotionEvents`, `AppVersion`, `PaintingSubjects`) hold
  vocabulary and pure calculation and may be called from any layer.

  ## What is a function here, and what is an action

  Reads are defined with their raising form only (`list_mysteries!/0`), so
  that they hand back the list itself; `get_*!/1` raises an error that
  renders as a 404. Writes keep both forms and return `{:ok, record}` or
  `{:error, %Ash.Error.Invalid{}}`. A page builds its form with
  `form_to_<function>`; a dry run asks for the changeset with
  `changeset_to_<function>`.

  The rules that span resources are expressions on the resources rather
  than code here:

    * **Visibility.** A set is hidden from public surfaces when any of its
      meditations is archived, or when it has none. That is
      `MeditationSet`'s `visible?` calculation and its `:visible` read.
    * **Prayer order.** A set's meditations are ordered by the join row, so
      `set_memberships` is sorted and `meditations` is read through it.
    * **Byline.** A set's byline is its own or the one its meditations agree
      on: the `derived_*` and `byline_*` calculations.
    * **Reporting.** Counts are aggregates and calculations on the sets and
      the completions; the dashboard's folds are the functions below.

  What stays as plain functions is the composition no action can express:
  signing narration URLs (`sign_meditation_narrations/1`, `fetch_meditation_audio/2`),
  the artwork a set actually shows (`artwork_record/1`), and the figures
  the admin dashboard draws.

  See `docs/ARCHITECTURE.md` for the rules this layout follows and
  `docs/ASH_MIGRATION.md` for how it got here.
  """
  use Ash.Domain,
    otp_app: :lumen_viae,
    extensions: [
      AshGraphql.Domain,
      AshJsonApi.Domain,
      AshPhoenix,
      AshAdmin.Domain,
      AshPaperTrail.Domain,
      AshAi
    ]

  # The GraphQL API's Rosary queries. See docs/GRAPHQL.md.
  graphql do
    # A mutation's validation errors stay in its own `errors` list, beside a
    # null `result`, each with a code. AshGraphql's root_level_errors? would
    # move them to the top level, but it also reports every query error
    # twice. See docs/GRAPHQL.md, "Recording a completion".
    queries do
      list LumenViae.Rosary.NarrationVoice, :voices, :offered, paginate_with: nil
      list LumenViae.Rosary.NarrationVoice, :retired_voices, :retired, paginate_with: nil
      read_one LumenViae.Rosary.SpokenRosary, :rosary_audio, :for_voice, allow_nil?: true
      read_one LumenViae.Rosary.RosaryContent, :rosary_content, :current, allow_nil?: false
      read_one LumenViae.Rosary.RosaryScript, :rosary_script, :expand, allow_nil?: true
      read_one LumenViae.Rosary.PrayerBook, :prayer_book, :current, allow_nil?: false
      read_one LumenViae.Rosary.ChantLibrary, :chant_library, :current, allow_nil?: false
      read_one LumenViae.Rosary.Consecration, :consecration, :current, allow_nil?: false
      read_one LumenViae.Rosary.TrueDevotion, :true_devotion, :current, allow_nil?: false
      read_one LumenViae.Rosary.CarloAcutis, :carlo_acutis, :current, allow_nil?: false
      read_one LumenViae.Rosary.MarianLibrary, :marian_library, :current, allow_nil?: false

      read_one LumenViae.Rosary.SpiritualReading, :spiritual_reading, :current, allow_nil?: false
      read_one LumenViae.Rosary.PaintingLibrary, :painting_library, :current, allow_nil?: false
      action LumenViae.Rosary.Meditation, :meditation_audio, :audio_for

      # The sets the public may see. Both read through :visible, so a set
      # hidden by an archived meditation, or holding none yet, is absent
      # from the list and a not-found error by id.
      list LumenViae.Rosary.MeditationSet, :visible_meditation_sets, :visible, paginate_with: nil

      get LumenViae.Rosary.MeditationSet, :meditation_set, :visible,
        hide_inputs: [:category],
        allow_nil?: true,
        description:
          "One set the public may see, by id. Null when it does not exist or is hidden: it holds an archived meditation, or no meditations yet."
    end

    # The one public write. LumenViaeWeb.GraphqlSchema puts the same guard
    # in front of it as POST /api/completions: a crawler check and a
    # per-address rate limit, on one budget shared with REST.
    mutations do
      create LumenViae.Rosary.Completion, :record_completion, :record_from_app
    end
  end

  # The versioned REST API at /api/v2, and the OpenAPI document generated
  # from it. The same capabilities as the GraphQL queries above, through
  # the same actions and policies: every read is one the public may make,
  # and the writes are the app's completion and devotion counts. See docs/JSON_API.md.
  json_api do
    prefix "/api/v2"

    open_api do
      group_by :resource
    end

    # Every read route says derive_sort? false itself. The resources say it
    # too, but AshJsonApi 1.7 reads the resource-level option under the
    # wrong key and offers a sort parameter regardless. The actions' own
    # order is part of the contract (see docs/ARCHITECTURE.md, "Order is
    # explicit"), so a client may not choose another.
    routes do
      # The sets the public may see. Both read through :visible, so a set
      # hidden by an archived meditation, or holding none yet, is absent
      # from the list and a 404 by id.
      base_route "/meditation-sets", LumenViae.Rosary.MeditationSet do
        index :visible do
          paginate? false
          name "listMeditationSets"
          derive_sort? false

          description "The sets the public may see, by category and then in creation order, optionally narrowed to one category. Never paginated. The same list as GET /api/meditation-sets?category=."
        end

        get :visible do
          name "getMeditationSet"
          derive_sort? false

          description "One set the public may see, by id. 404 when it does not exist or is hidden: it holds an archived meditation, or no meditations yet."
        end
      end

      base_route "/mysteries", LumenViae.Rosary.Mystery do
        index :in_prayer_order do
          paginate? false
          name "listMysteries"
          derive_sort? false
        end
      end

      base_route "/meditations", LumenViae.Rosary.Meditation do
        # A POST, though it writes nothing: the ids are a list, and a list
        # in a query string is spelled differently by Plug (ids[]=1&ids[]=2)
        # and by OpenAPI clients (ids=1&ids=2). In the body it is one JSON
        # array. GraphQL's meditationAudio is a POST for the same reason.
        route :post, "/audio", :audio_for do
          name "getMeditationAudio"
        end
      end

      base_route "/voices", LumenViae.Rosary.NarrationVoice do
        index :offered do
          paginate? false
          name "listVoices"
          derive_sort? false
        end

        index :retired do
          route "/retired"
          paginate? false
          name "listRetiredVoices"
          derive_sort? false
        end
      end

      base_route "/rosary-audio", LumenViae.Rosary.SpokenRosary do
        get :for_voice do
          route "/"
          name "getRosaryAudio"
          derive_sort? false
        end
      end

      # The Rosary's words, for a client that prays offline. The bare
      # request is the version and the date; the sections are named in
      # fields[rosary_content]=.
      base_route "/rosary-content", LumenViae.Rosary.RosaryContent do
        get :current do
          route "/"
          name "getRosaryContent"
          derive_sort? false
        end
      end

      # One Rosary's script, expanded: the reference for a client's own
      # expansion of the content document's script templates.
      base_route "/rosary-script", LumenViae.Rosary.RosaryScript do
        get :expand do
          route "/"
          name "getRosaryScript"
          derive_sort? false
        end
      end

      # The Prayer Book and the Chant Library, for a client that keeps them
      # offline. As with the Rosary's words, the bare request is the version
      # and the date; the sections are named in fields[prayer_book]= and
      # fields[chant_library]=.
      base_route "/prayer-book", LumenViae.Rosary.PrayerBook do
        get :current do
          route "/"
          name "getPrayerBook"
          derive_sort? false
        end
      end

      base_route "/chant-library", LumenViae.Rosary.ChantLibrary do
        get :current do
          route "/"
          name "getChantLibrary"
          derive_sort? false
        end
      end

      # The 33-day Consecration, kept offline the same way: the bare
      # request is the version and the date; the sections come when named
      # in fields[consecration]=.
      base_route "/consecration", LumenViae.Rosary.Consecration do
        get :current do
          route "/"
          name "getConsecration"
          derive_sort? false
        end
      end

      # True Devotion, the whole book, kept offline the same way: the
      # sections come when named in fields[true_devotion]=.
      base_route "/true-devotion", LumenViae.Rosary.TrueDevotion do
        get :current do
          route "/"
          name "getTrueDevotion"
          derive_sort? false
        end
      end

      # St. Carlo Acutis's page, kept offline the same way: the sections
      # come when named in fields[carlo_acutis]=.
      base_route "/carlo-acutis", LumenViae.Rosary.CarloAcutis do
        get :current do
          route "/"
          name "getCarloAcutis"
          derive_sort? false
        end
      end

      # The Marian Library, kept offline the same way: the sections come
      # when named in fields[marian_library]=.
      base_route "/marian-library", LumenViae.Rosary.MarianLibrary do
        get :current do
          route "/"
          name "getMarianLibrary"
          derive_sort? false
        end
      end

      # The Spiritual Reading catalogue, kept offline the same way: the
      # books come when named in fields[spiritual_reading]=.
      base_route "/spiritual-reading", LumenViae.Rosary.SpiritualReading do
        get :current do
          route "/"
          name "getSpiritualReading"
          derive_sort? false
        end
      end

      # The apps' paintings and what each is shown with, kept offline the
      # same way: the sections come when named in fields[painting_library]=.
      base_route "/paintings", LumenViae.Rosary.PaintingLibrary do
        get :current do
          route "/"
          name "getPaintings"
          derive_sort? false
        end
      end

      # Adds one to a day's count of a devotion, and keeps nothing else.
      base_route "/events", LumenViae.Rosary.DevotionTally do
        post :count_from_app do
          name "countDevotion"
        end
      end

      # A finished Rosary, through the same action as GraphQL's
      # recordCompletion, so the same stamp and checks apply.
      base_route "/completions", LumenViae.Rosary.Completion do
        post :record_from_app do
          name "recordCompletion"
        end

        # The same checks, nothing written: what bin/prod-feature-check
        # calls, so it can test the write without recording a Rosary.
        route :post, "/check", :check_record_from_app do
          name "checkCompletion"
        end
      end
    end
  end

  # Browsable at /admin/data, behind the console's login: a generic view of
  # every resource for the cases the console has no screen for.
  admin do
    show?(true)
  end

  # The version resources of Mystery, Meditation, MeditationSet, Author,
  # Painting, PaintingAssignment and the Prayer Book's entries
  # belong to the domain too, so AshAdmin can browse them. They have no
  # GraphQL type and no code interface: a version is read by an admin
  # looking for what changed, not by a client.
  paper_trail do
    include_versions? true
  end

  # A read is defined with its raising form only (`list_mysteries!/0`), so
  # that it hands back the list itself, as these functions always have. The
  # writes keep both forms and return `{:ok, record}` or
  # `{:error, %Ash.Error.Invalid{}}`.
  @read [:subject, :can, :can?, :action!]

  # What every listed set carries so that it can be shown as the app will
  # show it. The linked author, because a set with no painting of its own
  # still shows one when its author has a portrait (see `artwork_record/1`).
  # The derived byline, because a set with no `author` of its own still
  # prints one when its meditations agree.
  @set_context [:author_profile, :derived_author, :derived_source]

  # A set's meditations in the order it is prayed, each with what a page or
  # an API response renders beside it.
  @prayer_order [set_memberships: [meditation: [:mystery, :narrations]]]
  @visible_set_in_prayer_order @prayer_order ++ @set_context

  # The MCP server's tools over this domain's own actions, for an admin's
  # Claude (docs/MCP.md). Served only at /mcp, behind a sign-in, and run as
  # the admin, so the policies and the version history apply. What spans
  # actions (a set's order, history, imports) is in LumenViae.Console.
  #
  # A tool offers every input its action accepts, so a meditation is written
  # through :write_text and :edit_text, which accept no storage pointer.
  tools do
    tool :list_meditations, LumenViae.Rosary.Meditation, :detailed do
      description "Lists or searches meditations, archived ones included, oldest first, without their text. Filter by title, author, source, content (contains) or mystery_id; use read_meditation for the whole text."
      select [:id, :title, :author, :source, :mystery_id]
      load [:archived?, :narrated_voices, mystery: [:key]]
      filterable_fields [:id, :title, :content, :author, :source, :mystery_id]
      sortable_fields [:id, :title, :author]
      annotations read_only_hint: true
    end

    tool :read_meditation, LumenViae.Rosary.Meditation, :detailed do
      description "Reads one meditation whole: its text, its mystery, the voices that have recorded it, and the sets it is in."
      get_by :id
      load [:archived?, :narrated_voices, mystery: [:key], meditation_sets: [:visible?]]
      annotations read_only_hint: true
    end

    tool :create_meditation, LumenViae.Rosary.Meditation, :write_text do
      description "Adds a meditation to a mystery. It stays out of the site and the apps until it is in a set. The text must be verbatim from a public-domain source, with paragraph breaks. It has no recording, and record_meditation cannot make one for it: to have a meditation recorded, import it from a CSV that gives it an audio_filename."
      annotations destructive_hint: false
    end

    tool :update_meditation, LumenViae.Rosary.Meditation, :edit_text do
      description "Changes a meditation's title, text, author, source or mystery. Only the fields given change. Existing recordings keep speaking the old text until it is recorded again."
      annotations destructive_hint: true
    end

    tool :list_sets, LumenViae.Rosary.MeditationSet, :catalogue do
      description "Lists or searches meditation sets, hidden ones included, with how many meditations each holds. `visible?` is false for a set the public cannot see: it is empty or holds an archived meditation."
      load [:visible?, :meditation_count, :audio_count, :archived_count, :byline_author]
      filterable_fields [:id, :name, :category, :description, :labels, :author, :source]
      sortable_fields [:id, :name, :category]
      annotations read_only_hint: true
    end

    tool :read_set, LumenViae.Rosary.MeditationSet, :catalogue do
      description "Reads one set with its meditations, whole, in the order it is prayed."
      get_by :id

      load [
        :visible?,
        :byline_author,
        :byline_source,
        :artwork,
        set_memberships: [meditation: [:archived?, :narrated_voices]]
      ]

      annotations read_only_hint: true
    end

    tool :create_set, LumenViae.Rosary.MeditationSet, :create do
      description "Creates an empty set, hidden until it holds a meditation (arrange_set). category is joyful, sorrowful, glorious, luminous or seven_sorrows. labels: at most 3 of Intentions, Saints, Scriptural, Contemplative, Considerations, the first being its main group."
      annotations destructive_hint: false
    end

    tool :update_set, LumenViae.Rosary.MeditationSet, :update do
      description "Changes a set's name, category, description, labels, author or source. Only the fields given change; labels replace the whole list. For its meditations use arrange_set, for several sets' labels relabel_sets."
      annotations destructive_hint: true
    end

    tool :add_meditation_to_set, LumenViae.Rosary.SetMembership, :create do
      description "Puts a meditation in a set at a free place (order 1 to 7). To move, remove or replace meditations, use arrange_set."
      annotations destructive_hint: false
    end

    tool :list_authors, LumenViae.Rosary.Author, :alphabetical do
      description "Lists the authors a set can be linked to (a set's author_id)."
      load [:meditation_set_count]
      annotations read_only_hint: true
    end

    tool :create_author, LumenViae.Rosary.Author, :create do
      description "Adds an author a set can be linked to."
      annotations destructive_hint: false
    end

    tool :update_author, LumenViae.Rosary.Author, :update do
      description "Changes an author's name. The author text a set or a meditation carries itself stays as it is."
      annotations destructive_hint: true
    end

    tool :list_mysteries, LumenViae.Rosary.Mystery, :in_prayer_order do
      description "Lists the mysteries in prayer order, with their ids, scripture, fruit and key verse."
      load [:key, :meditation_count]
      annotations read_only_hint: true
    end

    tool :create_mystery, LumenViae.Rosary.Mystery, :create do
      description "Adds a mystery to a category. Rarely right: the Rosary's mysteries are all there already."
      annotations destructive_hint: false
    end

    tool :update_mystery, LumenViae.Rosary.Mystery, :update do
      description "Changes a mystery's name, description, scripture, fruit or key verse. Only the fields given change."
      annotations destructive_hint: true
    end

    tool :remove_artwork, LumenViae.Rosary.RemovedArtwork, :remove do
      description "Takes a record's painting down and keeps it, so restore_artwork can put it back. kind is meditation_set, author, mystery, category_card or painting; record_id is that record's id (both are in list_paintings)."
      annotations destructive_hint: true
    end

    tool :list_library_paintings, LumenViae.Rosary.Painting, :by_name do
      description "Lists or searches the apps' own paintings by name (joyful_annunciation), with the credit of each and what it is shown with. `artwork` is null for one not served: it has no picture, no alt text or no licence."
      load [:artwork, :assignments]
      filterable_fields [:id, :name]
      annotations read_only_hint: true
    end

    tool :update_painting, LumenViae.Rosary.Painting, :update do
      description "Changes one of the apps' paintings: its alt text, title, artist, year, licence, source or focal point. Only the fields given change. A new picture is uploaded on the Images page."
      annotations destructive_hint: true
    end

    tool :assign_painting, LumenViae.Rosary.PaintingAssignment, :assign do
      description "Shows a prayer, topic, order, hour, novena, antiphon, chant, chant_group, mystery or category with one of the apps' paintings, in place of the one it had. subject is <kind>:<id> (prayer:memorare, topic:penance, mystery:joyful_1); painting_name is in list_library_paintings. focal_x and focal_y go together, and frame it for this place only."
      annotations destructive_hint: true
    end

    tool :unassign_painting, LumenViae.Rosary.PaintingAssignment, :destroy do
      description "Takes a painting off a subject, by the assignment's id (in list_library_paintings). The app then shows the one it carries."
      annotations destructive_hint: true
    end

    tool :list_book_prayers, LumenViae.Rosary.BookPrayer, :in_order do
      description "Lists or searches the Prayer Book's prayers, without their words. Filter by key (the id the apps use, such as memorare), title or english (contains). read_book_prayer gives the words."
      select [:id, :key, :title, :latin_title, :origin, :search_words]
      filterable_fields [:id, :key, :title, :latin_title, :english]
      annotations read_only_hint: true
    end

    tool :read_book_prayer, LumenViae.Rosary.BookPrayer, :in_order do
      description "Reads one prayer of the Prayer Book whole, English and Latin."
      get_by :id
      annotations read_only_hint: true
    end

    tool :create_book_prayer, LumenViae.Rosary.BookPrayer, :create do
      description "Adds a prayer to the Prayer Book. It is public at once, on its own page and in search; put it under a topic next (arrange_book_prayer). The words must be verbatim from a public-domain or approved source. Latin, when given, pairs with the English line for line. The key can never be changed."
      annotations destructive_hint: false
    end

    tool :update_book_prayer, LumenViae.Rosary.BookPrayer, :update do
      description "Changes a prayer of the Prayer Book. Only the fields given change, and the apps and the website show it at once. A recording and the Spanish keep the old words. A novena's words are changed with reword_novena_part instead."
      annotations destructive_hint: true
    end

    tool :list_book_topics, LumenViae.Rosary.BookChapter, :in_order do
      description "Lists the Prayer Book's topics (Confession, Our Lady), each with its sections and the keys of the prayers under them."
      filterable_fields [:id, :key, :title, :topic]
      annotations read_only_hint: true
    end

    tool :update_book_topic, LumenViae.Rosary.BookChapter, :update do
      description "Changes a topic's names, note, search words or sections. sections replaces them all, so read the topic first. To add or take out one prayer use arrange_book_prayer."
      annotations destructive_hint: true
    end

    tool :arrange_book_prayer, LumenViae.Rosary.BookChapter, :arrange do
      description "Puts a prayer (prayer_id is its key) last under one section of a topic, named by the section's title; without a section, takes it out of the topic. id is the topic's, from list_book_topics."
      annotations destructive_hint: true
    end

    tool :list_book_orders, LumenViae.Rosary.BookOrder, :in_order do
      description "Lists the orders of prayer (Morning Prayers, Before Mass), each with the keys of its prayers in the order they are said."
      filterable_fields [:id, :key, :title]
      annotations read_only_hint: true
    end

    tool :create_book_order, LumenViae.Rosary.BookOrder, :create do
      description "Adds an order of prayer. prayer_ids are prayers' keys, in the order they are said. The key can never be changed."
      annotations destructive_hint: false
    end

    tool :update_book_order, LumenViae.Rosary.BookOrder, :update do
      description "Changes an order of prayer. Only the fields given change; prayer_ids replaces the whole list."
      annotations destructive_hint: true
    end

    tool :list_marian_songs, LumenViae.Rosary.BookAntiphon, :in_order do
      description "Lists the four songs to Mary that close the day, each with its season."
      annotations read_only_hint: true
    end

    tool :update_marian_song, LumenViae.Rosary.BookAntiphon, :update do
      description "Changes what a song to Mary or its season is called. Its words are a prayer's: update_book_prayer."
      annotations destructive_hint: true
    end

    tool :list_novenas, LumenViae.Rosary.BookNovena, :in_order do
      description "Lists the novenas, without their days."
      select [:id, :key, :title, :detail, :prayer_id, :chapter_id, :feast, :chant_ids]
      filterable_fields [:id, :key, :title]
      annotations read_only_hint: true
    end

    tool :read_novena, LumenViae.Rosary.BookNovena, :in_order do
      description "Reads one novena whole, every day and its parts."
      get_by :id
      annotations read_only_hint: true
    end

    tool :create_novena, LumenViae.Rosary.BookNovena, :create do
      description "Adds a novena. First add its twin prayer (create_book_prayer), holding the words of every day, and put it in the novena's topic: every part's text must stand in the twin word for word. prayer_id is the twin's key, chapter_id the topic's. Days are numbered from 1."
      annotations destructive_hint: false
    end

    tool :update_novena, LumenViae.Rosary.BookNovena, :update do
      description "Changes a novena. Only the fields given change; days replaces every day, so read it first. When words are added or taken away, give twin_english, the twin prayer's whole new text. To reword what is there use reword_novena_part."
      annotations destructive_hint: true
    end

    tool :reword_novena_part, LumenViae.Rosary.BookNovena, :reword_part do
      description "Changes one part's words, by its part id (in read_novena), on every day that says them and in the twin prayer."
      annotations destructive_hint: true
    end

    tool :list_removed_artwork, LumenViae.Rosary.RemovedArtwork, :newest_first do
      description "Lists the paintings taken down and not put back, newest first."
      select [:id, :kind, :record_id, :label, :removed_by, :inserted_at]
      annotations read_only_hint: true
    end

    tool :restore_artwork, LumenViae.Rosary.RemovedArtwork, :restore do
      description "Puts back a painting that was taken down, by its id in list_removed_artwork."
      annotations destructive_hint: false
    end

    tool :mark_painting_to_replace, LumenViae.Rosary.ArtworkToReplace, :mark do
      description "Marks a painting in use as one to find a better image for; it stays in use until a new one is uploaded. kind and record_id are as in list_paintings. list_paintings_to_replace lists the marked ones."
      annotations destructive_hint: false, idempotent_hint: true
    end

    tool :unmark_painting_to_replace, LumenViae.Rosary.ArtworkToReplace, :unmark do
      description "Takes the find-a-better-image mark off a painting, by the mark's id (mark_id in list_paintings_to_replace). Uploading a new painting clears the mark by itself."
      annotations destructive_hint: false
    end
  end

  resources do
    resource LumenViae.Rosary.Mystery do
      define :list_mysteries, action: :in_prayer_order, functions: @read

      define :list_mysteries_by_category,
        action: :by_category,
        args: [:category],
        functions: @read

      define :get_mystery, action: :read, get_by: [:id]
      define :create_mystery, action: :create
      define :update_mystery, action: :update
      define :delete_mystery, action: :destroy, default_options: [return_destroyed?: true]
      define :update_mystery_artwork, action: :record_artwork
      define :update_mystery_artwork_metadata, action: :update_artwork_metadata
      define :record_mystery_artwork_variants, action: :record_artwork_variants
    end

    resource LumenViae.Rosary.CategoryCard do
      define :list_category_cards, action: :read, functions: @read
      define :get_category_card, action: :by_slug, args: [:slug], not_found_error?: false
      define :create_category_card, action: :create, args: [:slug]
      define :update_category_card_artwork, action: :record_artwork
      define :update_category_card_artwork_metadata, action: :update_artwork_metadata
      define :record_category_card_artwork_variants, action: :record_artwork_variants
    end

    # The apps' paintings by name, and what each is shown with.
    resource LumenViae.Rosary.Painting do
      define :list_library_paintings, action: :by_name, functions: @read
      define :get_painting, action: :read, get_by: [:id]
      define :get_painting_by_name, action: :read, get_by: [:name], not_found_error?: false
      define :create_painting, action: :create
      define :update_painting, action: :update
      define :delete_painting, action: :destroy, default_options: [return_destroyed?: true]
      define :update_painting_artwork, action: :record_artwork
      define :record_painting_artwork_variants, action: :record_artwork_variants
    end

    resource LumenViae.Rosary.PaintingAssignment do
      define :list_painting_assignments, action: :by_subject, functions: @read
      define :get_painting_assignment, action: :read, get_by: [:id]
      define :assign_painting, action: :assign
      define :update_painting_assignment, action: :update
      define :unassign_painting, action: :destroy, default_options: [return_destroyed?: true]
    end

    resource LumenViae.Rosary.LibraryEdition

    resource LumenViae.Rosary.BookPrayer do
      define :list_book_prayers, action: :in_order, functions: @read
      define :get_book_prayer, action: :read, get_by: [:id]
      define :create_book_prayer, action: :create
      define :update_book_prayer, action: :update
      define :delete_book_prayer, action: :destroy, default_options: [return_destroyed?: true]
    end

    resource LumenViae.Rosary.BookChapter do
      define :list_book_chapters, action: :in_order, functions: @read
      define :get_book_chapter, action: :read, get_by: [:id]
      define :update_book_chapter, action: :update
      define :arrange_book_prayer, action: :arrange, args: [:prayer_id, {:optional, :section}]
    end

    resource LumenViae.Rosary.BookOrder do
      define :list_book_orders, action: :in_order, functions: @read
      define :get_book_order, action: :read, get_by: [:id]
      define :create_book_order, action: :create
      define :update_book_order, action: :update
      define :delete_book_order, action: :destroy, default_options: [return_destroyed?: true]
    end

    resource LumenViae.Rosary.BookAntiphon do
      define :list_book_antiphons, action: :in_order, functions: @read
      define :get_book_antiphon, action: :read, get_by: [:id]
      define :update_book_antiphon, action: :update
    end

    resource LumenViae.Rosary.BookNovena do
      define :list_book_novenas, action: :in_order, functions: @read
      define :get_book_novena, action: :read, get_by: [:id]
      define :create_book_novena, action: :create
      define :update_book_novena, action: :update
      define :reword_novena_part, action: :reword_part
      define :delete_book_novena, action: :destroy, default_options: [return_destroyed?: true]
    end

    resource LumenViae.Rosary.Meditation do
      define :list_meditations, action: :detailed, functions: @read

      define :list_meditations_with_sets,
        action: :detailed,
        default_options: [load: [:meditation_sets]],
        functions: @read

      define :get_meditation, action: :detailed, get_by: [:id]
      define :create_meditation, action: :create
      define :update_meditation, action: :update
      define :delete_meditation, action: :destroy, default_options: [return_destroyed?: true]
      define :archive_meditation, action: :archive
      define :unarchive_meditation, action: :unarchive
    end

    resource LumenViae.Rosary.MeditationSet do
      define :list_meditation_sets,
        action: :catalogue,
        default_options: [load: @set_context],
        functions: @read

      define :list_visible_meditation_sets,
        action: :visible,
        default_options: [load: @set_context],
        functions: @read

      define :list_visible_meditation_sets_with_meditations,
        action: :visible,
        default_options: [load: [:meditations | @set_context]],
        functions: @read

      define :list_visible_meditation_sets_by_category,
        action: :visible,
        args: [:category],
        default_options: [load: [:meditations | @set_context]],
        functions: @read

      # The same sets without their meditations, for a page that lists them
      # and says how many meditations each has and whether any is narrated.
      # `meditation_count` and `audio_count` answer those in the query, so
      # the text of every meditation is neither read from the database nor
      # kept in the page's process.
      define :list_visible_meditation_set_summaries,
        action: :visible,
        default_options: [load: [:meditation_count, :audio_count | @set_context]],
        functions: @read

      define :list_visible_meditation_set_summaries_by_category,
        action: :visible,
        args: [:category],
        default_options: [load: [:meditation_count, :audio_count | @set_context]],
        functions: @read

      define :get_meditation_set,
        action: :read,
        get_by: [:id],
        default_options: [load: [:meditations]]

      define :create_meditation_set, action: :create
      define :update_meditation_set, action: :update

      define :delete_meditation_set,
        action: :destroy,
        default_options: [return_destroyed?: true]

      define :update_meditation_set_artwork, action: :record_artwork
      define :update_meditation_set_artwork_metadata, action: :update_artwork_metadata
      define :record_meditation_set_artwork_variants, action: :record_artwork_variants
    end

    resource LumenViae.Rosary.SetMembership do
      define :add_meditation_to_set,
        action: :create,
        args: [:meditation_set_id, :meditation_id, :order]
    end

    resource LumenViae.Rosary.Completion do
      define :count_rosaries_by_form,
        action: :form_counts,
        args: [{:optional, :days}],
        functions: @read
    end

    resource LumenViae.Rosary.DevotionTally do
      define :count_devotions_by_event,
        action: :event_counts,
        args: [{:optional, :days}],
        functions: @read
    end

    resource LumenViae.Rosary.PageViewTally do
      define :page_view_report,
        action: :view_report,
        args: [{:optional, :days}],
        functions: @read
    end

    resource LumenViae.Rosary.Author do
      define :list_authors, action: :alphabetical, functions: @read
      define :get_author, action: :read, get_by: [:id]
      define :create_author, action: :create
      define :update_author, action: :update
      define :delete_author, action: :destroy, default_options: [return_destroyed?: true]
      define :update_author_artwork, action: :record_artwork
      define :update_author_artwork_metadata, action: :update_artwork_metadata
      define :record_author_artwork_variants, action: :record_artwork_variants
    end

    # The console's Images screen: a painting taken down is kept here, so
    # it can be put back.
    resource LumenViae.Rosary.RemovedArtwork do
      define :list_removed_artwork, action: :newest_first, functions: @read
      define :remove_artwork, action: :remove, args: [:kind, :record_id]
      define :restore_artwork, action: :restore
    end

    # The console's Images screen: a painting marked as one to find a
    # better image for, while it stays in use.
    resource LumenViae.Rosary.ArtworkToReplace do
      define :list_artwork_marks, action: :newest_first, functions: @read
      define :mark_artwork_to_replace, action: :mark, args: [:kind, :record_id]
      define :unmark_artwork_to_replace, action: :unmark
    end

    resource LumenViae.Rosary.Narration

    # No tables: the APIs' view of the narration voices, the spoken Rosary
    # the Rosary's words, the Prayer Book, the Chant Library, the
    # Consecration, True Devotion, St. Carlo's page, the Marian Library and
    # the Spiritual Reading catalogue, all of which are configuration or
    # fixed content rather than data.
    resource LumenViae.Rosary.NarrationVoice
    resource LumenViae.Rosary.SpokenRosary
    resource LumenViae.Rosary.RosaryContent
    resource LumenViae.Rosary.RosaryScript

    resource LumenViae.Rosary.PrayerBook do
      # The website's Prayers pages read the whole book at once, naming the
      # sections they draw in `load:`.
      define :get_prayer_book, action: :current, functions: @read
    end

    resource LumenViae.Rosary.ChantLibrary do
      # The website's Chant pages read the whole library at once, naming
      # the sections they draw in `load:`.
      define :get_chant_library, action: :current, functions: @read
    end

    resource LumenViae.Rosary.Consecration do
      # The website's Consecration pages read the whole document at once,
      # naming the sections they draw in `load:`.
      define :get_consecration, action: :current, functions: @read
    end

    resource LumenViae.Rosary.TrueDevotion do
      # The website's True Devotion pages read the book at once, naming
      # the sections they draw in `load:`.
      define :get_true_devotion, action: :current, functions: @read
    end

    resource LumenViae.Rosary.CarloAcutis
    resource LumenViae.Rosary.MarianLibrary

    resource LumenViae.Rosary.PaintingLibrary do
      define :get_painting_library, action: :current, functions: @read
    end

    resource LumenViae.Rosary.SpiritualReading do
      # The website's Spiritual Reading pages: the catalogue (`load:
      # [:books]`), and a book's text fetched from Gutenberg and cut, with
      # one chapter when its index is given (`%{chapter: 0}`; `cached_only:
      # true` answers `:cold` instead of fetching).
      define :get_spiritual_reading, action: :current, functions: @read
      define :read_spiritual_book, action: :book, args: [:book_id]
      # A book's LibriVox track list, fetched by the server and lined up
      # with its chapters (`cached_only: true` answers `:cold` instead of
      # fetching).
      define :read_spiritual_recording, action: :recording, args: [:book_id]
    end
  end

  require Ash.Query
  require Ash.Expr

  alias Ash.Error.Query.NotFound
  alias Ash.Resource.Info
  alias LumenViae.AshOpts
  alias LumenViae.Rosary.Artwork
  alias LumenViae.Rosary.Author
  alias LumenViae.Rosary.BookAntiphon
  alias LumenViae.Rosary.BookChapter
  alias LumenViae.Rosary.BookNovena
  alias LumenViae.Rosary.BookOrder
  alias LumenViae.Rosary.BookPrayer
  alias LumenViae.Rosary.Categories
  alias LumenViae.CentralTime
  alias LumenViae.Limits
  alias LumenViae.Rosary.Completion
  alias LumenViae.Rosary.CompletionForms
  alias LumenViae.Rosary.MeditationSet
  alias LumenViae.Rosary.Meditation
  alias LumenViae.Rosary.Mystery
  alias LumenViae.Rosary.Narration
  alias LumenViae.Rosary.PageViewTally.Buffer
  alias LumenViae.Rosary.PageViewTally.Origin
  alias LumenViae.Rosary.Painting
  alias LumenViae.Rosary.PaintingAssignment
  alias LumenViae.Rosary.PrayerBook.Book
  alias LumenViae.Rosary.SetMembership
  alias LumenViae.Rosary.Voices
  alias LumenViae.Images.Variants
  alias LumenViae.Storage.S3

  @doc """
  The process that holds the Spiritual Reading books' text on this machine
  (fetched from Project Gutenberg and cut), for the application to start.
  """
  def spiritual_reading_text, do: LumenViae.Rosary.SpiritualReading.Text

  @doc "The child spec of the table that keeps verified chant score pages."
  def chant_score_store, do: LumenViae.Rosary.ChantScore

  @doc """
  The process that holds the Spiritual Reading recordings' track lists on
  this machine (fetched from LibriVox), for the application to start.
  """
  def spiritual_reading_recordings, do: LumenViae.Rosary.SpiritualReading.Recording

  @doc """
  A page of a chant's sheet music, the packed drawing the apps draw, by
  its name in the assets bucket (`chant-salve-regina-simple-8748a1058c7c.lvscore`),
  fetched from there for the website's full score:
  `{:ok, bytes}`, `{:error, :not_found}` for a page the Chant Library does
  not name, or `{:error, :upstream_unreachable}`.
  """
  def fetch_chant_score_page(name), do: LumenViae.Rosary.ChantScore.fetch(name)

  @doc "A score page's name, from its URL in the Chant Library."
  def chant_score_page_name(url), do: LumenViae.Rosary.ChantScore.name(url)

  @doc """
  A Spiritual Reading book's text to store with the release, fetched from
  Gutenberg (`mix lumen_viae.store_books`): `{:ok, body}` once the body cuts
  into the same chapters as the whole download, or `{:error, reason}`.
  """
  def fetch_stored_book_body(info),
    do: LumenViae.Rosary.SpiritualReading.Stored.fetch_body(info)

  @doc "The stored text's file name for Gutenberg ebook `id`: `pg16772.txt`."
  def stored_book_file(id), do: LumenViae.Rosary.SpiritualReading.Stored.file(id)

  ## Mysteries
  #
  # list_mysteries!/0, list_mysteries_by_category!/1, get_mystery!/1,
  # create_mystery/1, update_mystery/2 and delete_mystery/1 are the code
  # interface defined in the resources block above.

  def count_mysteries(opts \\ []), do: Ash.count!(Mystery, AshOpts.take(opts))

  ## Meditations
  #
  # list_meditations!/0 and list_meditations_with_sets!/0 (oldest first, each
  # with its mystery and narrations; the second with its sets too),
  # get_meditation/1 and get_meditation!/1, create_meditation/1,
  # update_meditation/2, delete_meditation/1, archive_meditation/1 and
  # unarchive_meditation/1 are the code interface defined in the resources
  # block above. To validate attributes without writing them, as the CSV
  # import's dry run does, ask for the changeset:
  # changeset_to_create_meditation/1, changeset_to_update_meditation/2.

  def count_meditations(opts \\ []), do: Ash.count!(Meditation, AshOpts.take(opts))

  def meditation_archived?(%{archived_at: archived_at}), do: not is_nil(archived_at)

  @doc """
  Returns whichever of the given audio filenames are already claimed by a
  meditation, so an import can warn before it overwrites their audio. A
  meditation claims the filename it is recorded under (`audio_url`) and
  the one it was imported to be recorded under (`narration_filename`),
  which it holds even while no recording has landed.
  """
  def list_taken_audio_urls(audio_urls, opts \\ [])
  def list_taken_audio_urls([], _opts), do: []

  def list_taken_audio_urls(audio_urls, opts) do
    Meditation
    |> Ash.Query.for_read(:with_audio_filenames, %{audio_urls: audio_urls})
    |> Ash.Query.select([:audio_url, :narration_filename])
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.flat_map(&[&1.audio_url, &1.narration_filename])
    |> Enum.filter(&(&1 in audio_urls))
    |> Enum.uniq()
  end

  @doc """
  The lines of an error from one of this domain's writes, as
  `"field: message; field: message"`, for the reports the import and the
  mix tasks print. Takes what a write returns in its `{:error, _}`, or a
  changeset from one of the `changeset_to_*` functions.

  `error_details/1` is the same reading as a map, for the API's envelope.
  """
  def error_summary(%{errors: errors}) when is_list(errors) do
    errors
    |> Enum.flat_map(&form_errors/1)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.map_join("; ", fn {field, messages} -> "#{field}: #{Enum.join(messages, ", ")}" end)
  end

  # The same reading of an error that an AshPhoenix form shows beside a
  # field, so a report and a form never describe one failure two ways. An
  # error with no field of its own (a record that was not found, say) is
  # reported under `base`.
  defp form_errors(error) do
    case AshPhoenix.FormData.Error.impl_for(error) &&
           AshPhoenix.FormData.Error.to_form_error(error) do
      empty when empty in [nil, false, []] ->
        [{:base, Exception.message(error)}]

      form_errors ->
        form_errors
        |> List.wrap()
        |> Enum.map(fn {field, message, vars} ->
          {field,
           Regex.replace(~r"%{(\w+)}", message, fn whole, key ->
             case Enum.find(vars, fn {name, _value} -> to_string(name) == key end) do
               {_name, value} -> to_string(value)
               nil -> whole
             end
           end)}
        end)
    end
  end

  ## Narration

  defdelegate list_voices(), to: Voices, as: :list
  defdelegate default_voice(), to: Voices, as: :default
  defdelegate fetch_voice(slug), to: Voices, as: :fetch

  @doc """
  How many meditations each voice has recorded, as `%{voice => count}`.
  """
  def narration_counts_by_voice(opts \\ []) do
    Narration
    |> Ash.Query.select([:voice])
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.frequencies_by(& &1.voice)
  end

  @doc """
  Meditation ids that have a recording in `voice_slug`.
  """
  def meditation_ids_with_narration(voice_slug, opts \\ []) do
    Narration
    |> Ash.Query.for_read(:in_voice, %{voice: voice_slug})
    |> Ash.Query.select([:meditation_id])
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.map(& &1.meditation_id)
  end

  @doc """
  Records that `s3_key` now holds `voice`'s recording of the meditation.

  Called by the audio pipeline's callers once the upload has succeeded; a
  row here is a promise that the object exists. Returns the meditation with
  its narrations reloaded so the caller can go on rendering it.
  """
  def record_narration(%{id: meditation_id} = meditation, voice_slug, s3_key, opts \\ [])
      when is_binary(voice_slug) and is_binary(s3_key) do
    with {:ok, _voice} <- Voices.fetch(voice_slug),
         {:ok, _narration} <-
           Narration
           |> Ash.Changeset.for_create(:record, %{
             meditation_id: meditation_id,
             voice: voice_slug,
             s3_key: s3_key
           })
           |> Ash.create(AshOpts.take(opts)) do
      {:ok, %{meditation | narrations: narrations_of(meditation_id, opts)}}
    end
  end

  @doc """
  Stores `voice`'s recording of a meditation line by line, each line a map
  with `text`, `start` and `end` (seconds into that recording). Returns the
  narration, or `{:error, :not_recorded}` when the voice has no recording
  of it. A later `record_narration/4` for the pair clears them.
  """
  def time_narration(meditation_id, voice_slug, lines, opts \\ [])
      when is_binary(voice_slug) and is_list(lines) do
    case Enum.find(narrations_of(meditation_id, opts), &(&1.voice == voice_slug)) do
      nil ->
        {:error, :not_recorded}

      narration ->
        narration
        |> Ash.Changeset.for_update(:time_lines, %{lines: lines})
        |> Ash.update(AshOpts.take(opts))
    end
  end

  defp narrations_of(meditation_id, opts) do
    Narration
    |> Ash.Query.for_read(:for_meditation, %{meditation_id: meditation_id})
    |> Ash.read!(AshOpts.take(opts))
  end

  @doc """
  The voices a meditation can be heard in, default first, each with the S3
  key of its recording and its line timings (nil when untimed or not
  loaded): `[%{voice: %Voice{}, s3_key: key, lines: lines}]`.

  Only configured voices count. A row for a voice that has since been
  removed from config is a file nobody can be offered, so it is left out
  rather than rendered as a voice the app has no name for. Uses the
  loaded relationship when the meditation carries one, and asks the
  table otherwise.
  """
  def meditation_narrations(%{id: meditation_id} = meditation, opts \\ []) do
    rows =
      case Map.get(meditation, :narrations) do
        narrations when is_list(narrations) -> narrations
        _not_loaded -> narrations_of(meditation_id, opts)
      end

    by_voice = Map.new(rows, &{&1.voice, &1})

    Voices.list()
    |> Enum.flat_map(fn voice ->
      case Map.fetch(by_voice, voice.slug) do
        {:ok, row} -> [%{voice: voice, s3_key: row.s3_key, lines: lines_of(row)}]
        :error -> []
      end
    end)
  end

  # A narration loaded without its lines reads as untimed.
  defp lines_of(%{lines: lines}) when is_list(lines), do: lines
  defp lines_of(_row), do: nil

  @doc """
  Every narration of a meditation as a presigned URL, default voice first:
  `[%{voice: %Voice{}, url: url}]`. A narration whose URL could not be
  signed is left out rather than rendered as a link that will fail.
  """
  def sign_meditation_narrations(meditation) do
    ttl = audio_url_ttl()

    meditation
    |> meditation_narrations()
    |> Enum.flat_map(fn %{voice: voice, s3_key: s3_key} ->
      case S3.generate_presigned_url(s3_key, expires_in: ttl) do
        {:ok, url} -> [%{voice: voice, url: url}]
        {:error, _reason} -> []
      end
    end)
  end

  @doc """
  Generates a pre-signed URL for a meditation's narration in the default
  voice - or, when the default voice has not recorded it yet, in the first
  voice that has. This is what the website plays and what the legacy single
  `audio_url` field carries.

  Returns nil when the meditation has no narration or the URL could not be
  signed.

  ## Examples

      iex> get_meditation_audio_url(%Meditation{narrations: [...]})
      "https://lumenviae-audio.s3.us-east-2.amazonaws.com/voices/female/meditation1.mp3?..."

      iex> get_meditation_audio_url(%Meditation{narrations: []})
      nil
  """
  def get_meditation_audio_url(meditation) do
    case fetch_meditation_audio(meditation) do
      {:ok, %{url: url}} -> url
      _none -> nil
    end
  end

  @doc """
  A meditation's narration in one voice as a URL, with the voice and the
  moment that URL stops working.

  The plain `get_meditation_audio_url/1` above cannot say when what it
  returned expires, so a client that caches the URL has no way to know it
  has gone stale except by being refused. This returns both, which is what
  a client storing audio for offline use actually needs.

  `voice_slug` is nil for the default voice, falling back to whichever
  voice has recorded the meditation when the default has not; a named voice
  is exact, since a client asking for the male voice has made a choice. A
  retired (hidden) voice's slug is served by its successor
  (`Voices.resolve/1`).

  Returns `{:ok, %{voice: %Voice{}, url: url, expires_at: %DateTime{}, lines: lines}}`
  (`lines` the recording's timed lines, or nil where it has none),
  `{:error, :unknown_voice}` for a slug that is not configured, or `:error`
  when the meditation has no such narration or the URL could not be signed.
  """
  def fetch_meditation_audio(meditation, voice_slug \\ nil)

  def fetch_meditation_audio(meditation, nil) do
    case meditation_narrations(meditation) do
      [] -> :error
      [first | _] -> sign_narration(first)
    end
  end

  def fetch_meditation_audio(meditation, voice_slug) when is_binary(voice_slug) do
    with {:ok, voice} <- Voices.resolve(voice_slug) do
      meditation
      |> meditation_narrations()
      |> Enum.find(&(&1.voice.slug == voice.slug))
      |> case do
        nil -> :error
        narration -> sign_narration(narration)
      end
    end
  end

  defp sign_narration(%{voice: voice, s3_key: s3_key} = narration) do
    ttl = audio_url_ttl()

    case S3.generate_presigned_url(s3_key, expires_in: ttl) do
      {:ok, url} ->
        expires_at =
          DateTime.utc_now() |> DateTime.add(ttl, :second) |> DateTime.truncate(:second)

        {:ok, %{voice: voice, url: url, expires_at: expires_at, lines: narration.lines}}

      {:error, _reason} ->
        :error
    end
  end

  @doc """
  How many seconds a presigned audio URL stays valid.

  Read at call time rather than compiled in: every other AWS setting is
  resolved in `runtime.exs`, and a `compile_env` read of a runtime key
  raises at boot.
  """
  def audio_url_ttl do
    Application.get_env(:lumen_viae, :audio_url_ttl_seconds, 3600)
  end

  ## Authors
  #
  # list_authors!/0, get_author!/1, create_author/1, update_author/2,
  # delete_author/1, update_author_artwork/2 (a completed upload) and
  # update_author_artwork_metadata/2 (what the curator typed) are the code
  # interface defined in the resources block above.

  ## Meditation sets
  #
  # create_meditation_set/1, update_meditation_set/2, delete_meditation_set/1,
  # update_meditation_set_artwork/2 (a completed upload) and
  # update_meditation_set_artwork_metadata/2 (what the curator typed) are
  # the code interface defined in the resources block above, as are the
  # reads:
  #
  #   * list_meditation_sets!/0 - every set, by category and then creation
  #     order, each with its linked author and its derived byline. The
  #     admin's list.
  #   * get_meditation_set!/1 - one set with its meditations, oldest first.
  #     Prefer get_meditation_set_with_ordered_meditations!/1 when the order
  #     the set is prayed in matters.
  #
  # The visible reads are further down.

  def count_meditation_sets(opts \\ []), do: Ash.count!(MeditationSet, AshOpts.take(opts))

  @doc """
  Number of meditations a set of the given category is expected to hold. The
  Seven Sorrows are prayed as seven; every other category is a five-decade
  Rosary.
  """
  def expected_meditation_count("seven_sorrows"), do: 7
  def expected_meditation_count(_category), do: 5

  @doc """
  The set with this name, or nil.

  Names repeat across categories - the four Liguori sets are all
  "St. Alphonsus Liguori" - so a category narrows the search when the
  caller has one. Without a category the name must be unique: several
  matches answer nil rather than one of them at random, since anything
  that then appended to "the" set would land in whichever came first.
  """
  def get_meditation_set_by_name(name, category \\ nil, opts \\ [])

  def get_meditation_set_by_name(name, nil, opts) do
    case named_sets(name, nil) |> Ash.Query.limit(2) |> Ash.read!(AshOpts.take(opts)) do
      [set] -> set
      _none_or_several -> nil
    end
  end

  def get_meditation_set_by_name(name, category, opts) do
    name |> named_sets(category) |> Ash.read_one!(AshOpts.take(opts))
  end

  @doc """
  How many sets carry this name, across every category.
  """
  def count_meditation_sets_by_name(name, opts \\ []) do
    name |> named_sets(nil) |> Ash.count!(AshOpts.take(opts))
  end

  defp named_sets(name, category) do
    Ash.Query.for_read(MeditationSet, :named, %{name: name, category: category})
  end

  @doc """
  The visible sets shown with no author: neither their own nor one every
  meditation in them agrees on (`MeditationSet.byline_author`). With a
  meditation id, only the sets holding that meditation. For the
  meditation edit page, so an edit that empties a set's byline is seen
  (set 25 shipped that way on 7 Nov 2026).
  """
  def visible_sets_without_byline(meditation_id \\ nil, opts \\ []) do
    MeditationSet
    |> Ash.Query.for_read(:visible)
    |> holding(meditation_id)
    |> Ash.Query.load(:byline_author)
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.filter(&is_nil(&1.byline_author))
  end

  defp holding(query, nil), do: query

  defp holding(query, meditation_id),
    do: Ash.Query.filter(query, exists(meditations, id == ^meditation_id))

  @doc """
  Ids of the sets still waiting for a painting, for the admin dashboard.

  Id-shaped rather than a count because the dashboard only reports on sets
  the public can reach.
  """
  def meditation_set_ids_missing_artwork(opts \\ []) do
    MeditationSet
    |> Ash.Query.for_read(:missing_artwork)
    |> Ash.Query.select([:id])
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.map(& &1.id)
  end

  @doc """
  Returns `%{author_id => set count}` for every author with at least one set
  linked to them, so the authors list can say what each portrait is covering.
  """
  def meditation_set_counts_by_author(opts \\ []) do
    Author
    |> Ash.Query.select([:id])
    |> Ash.Query.load(:meditation_set_count)
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.reject(&(&1.meditation_set_count == 0))
    |> Map.new(&{&1.id, &1.meditation_set_count})
  end

  @doc """
  Stable public URL for a set's or a meditation's artwork, or nil.

  Unlike the audio URLs above this signs nothing and never expires: artwork
  lives in the public assets bucket precisely so a client can cache it and
  still show it during offline prayer. Building it is pure string work with
  no I/O, so callers may do it per row without thinking about cost.
  """
  def artwork_url(%{image_key: key}), do: S3.public_url(key)
  def artwork_url(_record), do: nil

  @doc """
  The WebP display variants of a record's painting that are known to be in
  S3, as `[{width, url}]` narrowest first: only the widths recorded in
  `image_variant_widths`, never ones inferred from the original's size, so
  a page that offers them cannot point at an object that is not there. An
  empty list means "draw the original". Pure string work, like
  `artwork_url/1`.
  """
  @spec artwork_variant_urls(map | nil) :: [{pos_integer, String.t()}]
  def artwork_variant_urls(%{image_key: key, image_variant_widths: widths})
      when is_binary(key) and key != "" and is_list(widths) do
    widths
    |> Enum.sort()
    |> Enum.map(&{&1, S3.public_url(Variants.key(key, &1))})
  end

  def artwork_variant_urls(_record), do: []

  @doc """
  Every painting the server serves, for the console's Images screen: each
  meditation set's, each author's portrait, each mystery's and each
  category card's, and each painting of the apps' library, as long as it
  has one. A list of maps, sets first and then authors, mysteries, cards and
  the library, each in the order its own list keeps:

    * `:kind` - `"meditation_set"`, `"author"`, `"mystery"`,
      `"category_card"` or `"painting"`
    * `:id`, `:label`, `:category` (nil for an author)
    * `:record` - the record, for its credit and focal point
    * `:url` and `:thumb_url` - the original, and the narrowest variant
      (the original where there is none)
    * `:served?` - published (alt text and a licence), so the apps show it
    * `:visible?` - for a set, whether the public sees the set at all
    * `:set_count` - for an author, how many sets name them
    * `:subjects` - for a painting of the library, what it is shown with
    * `:to_replace` - the find-a-better-image mark on this painting, or
      nil: a mark made on a painting since replaced does not count
  """
  def paintings_in_use(opts \\ []) do
    counts = meditation_set_counts_by_author(opts)

    marks =
      Map.new(list_artwork_marks!(opts), fn mark -> {{mark.kind, mark.record_id}, mark} end)

    sets =
      for set <- list_meditation_sets!(Keyword.put(opts, :load, [:visible?])),
          has_painting?(set) do
        painting("meditation_set", set, set.name, set.category)
        |> Map.put(:visible?, set.visible?)
      end

    authors =
      for author <- list_authors!(opts), has_painting?(author) do
        painting("author", author, author.name, nil)
        |> Map.put(:set_count, Map.get(counts, author.id, 0))
      end

    mysteries =
      for mystery <- list_mysteries!(opts), has_painting?(mystery) do
        painting("mystery", mystery, mystery.name, mystery.category)
      end

    cards =
      for card <- list_category_cards!(opts), has_painting?(card) do
        label = Categories.label(card.slug) <> " card"
        painting("category_card", card, label, card.slug)
      end

    library =
      for row <- list_library_paintings!(Keyword.put(opts, :load, [:assignments])),
          has_painting?(row) do
        painting("painting", row, row.name, nil)
        |> Map.put(:subjects, Enum.map(row.assignments, & &1.subject))
      end

    for painting <- sets ++ authors ++ mysteries ++ cards ++ library do
      mark = Map.get(marks, {painting.kind, painting.id})
      to_replace = if mark && mark.image_key == painting.record.image_key, do: mark
      Map.put(painting, :to_replace, to_replace)
    end
  end

  @doc """
  The paintings in use marked as ones to find a better image for, the
  latest marked first (`paintings_in_use/1`'s maps).
  """
  def paintings_to_replace(opts \\ []) do
    opts
    |> paintings_in_use()
    |> Enum.filter(& &1.to_replace)
    |> Enum.sort_by(&{DateTime.to_unix(&1.to_replace.inserted_at), &1.to_replace.id}, :desc)
  end

  defp has_painting?(%{image_key: key}), do: is_binary(key) and key != ""

  defp painting(kind, record, label, category) do
    url = artwork_url(record)

    thumb =
      case artwork_variant_urls(record) do
        [{_width, smallest} | _] -> smallest
        [] -> url
      end

    %{
      kind: kind,
      id: record.id,
      label: label,
      category: category,
      record: record,
      url: url,
      thumb_url: thumb,
      served?: Artwork.publishable?(record)
    }
  end

  @doc """
  A category's card, created the first time it is needed: the console
  calls this when a curator first saves a card's painting, so no row
  exists until one is wanted.
  """
  def ensure_category_card(slug, opts \\ []) do
    case get_category_card(slug, opts) do
      {:ok, nil} -> create_category_card(slug, opts)
      {:ok, card} -> {:ok, card}
      {:error, error} -> {:error, error}
    end
  end

  @doc """
  The record whose artwork a set displays: the set itself when its own
  artwork is publishable, otherwise its linked author, otherwise nil.

  The same shape as the byline derivation: what the set carries always
  wins, the author only fills a gap. The clients cannot tell the two
  apart - both render through the same image fields - which is what lets a
  portrait uploaded once cover every set under that author with no API or
  app change.

  The linked author must be loaded for the fallback to apply; the list and
  visible-set reads load it. Where it is not loaded the set behaves as if
  it had no author.
  """
  def artwork_record(set) do
    author = Map.get(set, :author_profile)

    cond do
      Artwork.publishable?(set) -> set
      Artwork.publishable?(author) -> author
      true -> nil
    end
  end

  @doc """
  What the app draws for a set: `:served` when a publishable painting or
  portrait exists, `:unpublishable` when a painting is uploaded but still
  needs a description or a licence, `:missing` when there is nothing at all.

  The set's linked author must be loaded; `list_meditation_sets!/1` does
  that.
  """
  def artwork_state(set) do
    cond do
      artwork_record(set) -> :served
      set.image_key -> :unpublishable
      true -> :missing
    end
  end

  @doc """
  Fetches a set with its meditations in the order the set is prayed, which
  lives on the join row rather than on the meditations themselves. Hidden
  sets included: this is the admin's read.

  Raises an error that renders as a 404 when the set does not exist.
  """
  def get_meditation_set_with_ordered_meditations!(id, opts \\ []) do
    MeditationSet
    |> Ash.get!(id, [load: @prayer_order] ++ AshOpts.take(opts))
    |> in_prayer_order()
  end

  @doc """
  A set's meditations in the order the set is prayed, with mysteries and
  narrations loaded.
  """
  def list_meditations_in_set(set_id, opts \\ []) do
    SetMembership
    |> Ash.Query.for_read(:in_set, %{meditation_set_id: set_id})
    |> Ash.Query.load(meditation: [:mystery, :narrations])
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.map(& &1.meditation)
  end

  # The many-to-many cannot be sorted by its join row, so prayer order is
  # read from the memberships and written over `meditations`, which is the
  # field every page and JSON view reads.
  defp in_prayer_order(%{set_memberships: memberships} = set) when is_list(memberships) do
    %{set | meditations: Enum.map(memberships, & &1.meditation)}
  end

  ## Visible meditation sets (public surfaces)
  #
  # A set is "visible" when it has at least one meditation and none of them
  # is archived. Archiving a single meditation therefore hides every set
  # that contains it from the public site and both APIs, and a set stays
  # hidden until it is given its first meditation, while the admin functions
  # above keep returning everything. The rule is MeditationSet's `visible?`
  # calculation, and these all go through its `:visible` read:
  #
  #   * list_visible_meditation_sets!/0
  #   * list_visible_meditation_sets_with_meditations!/0
  #   * list_visible_meditation_sets_by_category!/1 (with meditations)
  #   * list_visible_meditation_set_summaries!/0 and
  #     list_visible_meditation_set_summaries_by_category!/1 (with the counts
  #     of meditations and narrated meditations instead of the meditations)
  #
  # Each set comes with its linked author and its derived byline.

  @doc """
  Same as `get_meditation_set_with_ordered_meditations!/1` but raises its
  404 for a hidden set too - one holding an archived meditation, or none at
  all - so hidden sets cannot be reached by direct URL. A set it returns
  always has at least one meditation.
  """
  def get_visible_meditation_set_with_ordered_meditations!(id, opts \\ []) do
    MeditationSet
    |> Ash.get!(id, [action: :visible, load: @visible_set_in_prayer_order] ++ AshOpts.take(opts))
    |> in_prayer_order()
  end

  # The id column is a bigint, and a number outside its range is rejected by
  # the driver as an encoding error rather than as a missing row - which
  # reached a client as a 500 with a stacktrace for what is only a nonsense
  # URL.
  @id_range 1..9_223_372_036_854_775_807

  @doc """
  Result-shaped sibling of
  `get_visible_meditation_set_with_ordered_meditations!/1`.

  Returns `{:ok, set}`, or `{:error, :not_found}` for a set that does not
  exist, is not an id at all, is a number no id could ever be, or is hidden
  because one of its meditations is archived or it has none. The bang version stays for
  the pages, where a 404 by exception is the right answer; the API wants
  the error in hand so it goes through the fallback controller and comes
  back in the same envelope as every other error.

  With `lang:` (the v1 API's `?lang=`), the set also carries its
  `translations` (`LumenViae.Rosary.Meditation.SetTranslations`) and
  `set_translation` (`LumenViae.Rosary.Meditation.SetTextTranslation`):
  the Spanish of its meditations and of its own name, author, description,
  source and image alt for `"es"`, none otherwise. Without it, the
  read is exactly as before.
  """
  def fetch_visible_meditation_set(id, opts \\ []) do
    {lang, opts} = Keyword.pop(opts, :lang)

    with {:ok, id} <- set_id(id),
         {:ok, set} <- get_visible_set(id, lang, opts) do
      {:ok, in_prayer_order(set)}
    else
      :error ->
        {:error, :not_found}

      # Only a missing or hidden set is "not found". Anything else is a
      # fault, and answering 404 for it would hide the fault.
      {:error, %Ash.Error.Invalid{errors: errors} = error} ->
        if Enum.any?(errors, &is_struct(&1, Ash.Error.Query.NotFound)),
          do: {:error, :not_found},
          else: raise(error)

      {:error, error} ->
        raise error
    end
  end

  defp get_visible_set(id, nil, opts) do
    Ash.get(
      MeditationSet,
      id,
      [action: :visible, load: @visible_set_in_prayer_order] ++ AshOpts.take(opts)
    )
  end

  defp get_visible_set(id, lang, opts) do
    MeditationSet
    |> Ash.Query.for_read(:visible, %{lang: lang}, AshOpts.take(opts))
    |> Ash.Query.filter(id == ^id)
    |> Ash.Query.load(@visible_set_in_prayer_order ++ [:translations, :set_translation])
    |> Ash.read_one(AshOpts.take(opts))
    |> case do
      {:ok, nil} -> :error
      result -> result
    end
  end

  defp set_id(id) when is_integer(id), do: if(id in @id_range, do: {:ok, id}, else: :error)

  defp set_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {id, ""} -> set_id(id)
      _not_an_id -> :error
    end
  end

  defp set_id(_id), do: :error

  @doc """
  Returns a MapSet of ids of sets that are hidden from public surfaces:
  those containing at least one archived meditation, and those with no
  meditations yet. `meditation_set_stats/0` says which of the two a set is,
  since an empty set is the one with no entry there.
  """
  def hidden_meditation_set_ids(opts \\ []) do
    MeditationSet
    |> Ash.Query.filter(not visible?)
    |> Ash.Query.select([:id])
    |> Ash.read!(AshOpts.take(opts))
    |> MapSet.new(& &1.id)
  end

  ## Set membership
  #
  # add_meditation_to_set/3 (set id, meditation id, order) is the code
  # interface defined in the resources block above.

  @doc """
  Takes a meditation out of a set. Removing one that is not in the set is
  not an error.
  """
  def remove_meditation_from_set(set_id, meditation_id, opts \\ []) do
    SetMembership
    |> Ash.Query.for_read(:in_set, %{meditation_set_id: set_id}, AshOpts.take(opts))
    |> Ash.Query.filter(meditation_id == ^meditation_id)
    |> Ash.bulk_destroy!(:destroy, %{}, AshOpts.take(opts))

    :ok
  end

  @doc """
  Makes a set hold exactly these meditations, prayed in this order: what is
  missing from `meditation_ids` leaves the set, and the rest are added or
  moved. All of it or none. Returns `{:ok, set}`, the set with its
  meditations in their new order, or `{:error, error}`.
  """
  def arrange_meditation_set(set_id, meditation_ids, opts \\ []) do
    ash_opts = AshOpts.take(opts)

    all_or_nothing(SetMembership, fn ->
      with {:ok, _set} <- get_meditation_set(set_id, ash_opts),
           :ok <- empty_set(set_id, ash_opts),
           {:ok, _memberships} <- fill_set(set_id, meditation_ids, ash_opts) do
        {:ok, get_meditation_set_with_ordered_meditations!(set_id, ash_opts)}
      end
    end)
  end

  # The rows are replaced rather than reordered: a set holds one meditation
  # at each place, so two cannot trade places one at a time.
  defp empty_set(set_id, ash_opts) do
    SetMembership
    |> Ash.Query.for_read(:in_set, %{meditation_set_id: set_id}, ash_opts)
    |> Ash.bulk_destroy!(:destroy, %{}, ash_opts)

    :ok
  end

  defp fill_set(set_id, meditation_ids, ash_opts) do
    meditation_ids
    |> Enum.with_index(1)
    |> each_ok(fn {id, order} -> add_meditation_to_set(set_id, id, order, ash_opts) end)
  end

  @doc """
  Gives every one of these sets the same labels, replacing their own. All of
  them or none. Returns `{:ok, sets}` or `{:error, error}`.
  """
  def relabel_meditation_sets(set_ids, labels, opts \\ []) do
    update_each(MeditationSet, set_ids, opts, &get_meditation_set/2, fn set, ash_opts ->
      update_meditation_set(set, %{labels: labels}, ash_opts)
    end)
  end

  @doc """
  Archives every one of these meditations, which hides each set that holds
  one. All of them or none. Returns `{:ok, meditations}` or
  `{:error, error}`.
  """
  def archive_meditations(ids, opts \\ []),
    do: update_each(Meditation, ids, opts, &get_meditation/2, &archive_meditation/2)

  @doc "Puts these archived meditations back in circulation, all or none."
  def unarchive_meditations(ids, opts \\ []),
    do: update_each(Meditation, ids, opts, &get_meditation/2, &unarchive_meditation/2)

  defp update_each(resource, ids, opts, get, update) do
    ash_opts = AshOpts.take(opts)

    update_one = fn id ->
      with {:ok, record} <- get.(id, ash_opts), do: update.(record, ash_opts)
    end

    all_or_nothing(resource, fn -> ids |> Enum.uniq() |> each_ok(update_one) end)
  end

  @doc """
  Runs `fun` in one transaction and returns what it answers, `{:ok, value}`
  or `{:error, error}`. An error undoes every write `fun` made, so `fun`
  must stop at its first failed one: nothing after it can succeed.
  """
  def all_or_nothing(resource \\ Meditation, fun) do
    with {:ok, answer} <- Ash.transact(resource, fun), do: answer
  end

  # Runs `fun` on each item in turn, and stops at the first error.
  defp each_ok(items, fun) do
    Enum.reduce_while(items, {:ok, []}, fn item, {:ok, done} ->
      case fun.(item) do
        {:ok, result} -> {:cont, {:ok, done ++ [result]}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  @doc """
  The order an appended meditation should take in a set: one past the
  highest order currently used.
  """
  def next_order_in_set(set_id, opts \\ []) do
    highest =
      SetMembership
      |> Ash.Query.for_read(:in_set, %{meditation_set_id: set_id})
      |> Ash.max!(:order, AshOpts.take(opts))

    (highest || 0) + 1
  end

  ## Admin content statistics

  def count_archived_meditations(opts \\ []) do
    Meditation |> Ash.Query.for_read(:archived) |> Ash.count!(AshOpts.take(opts))
  end

  @doc """
  Returns a map of mystery_id => meditation count for every mystery that has
  at least one meditation.
  """
  def meditation_counts_by_mystery(opts \\ []), do: mystery_counts(:meditation_count, opts)

  @doc """
  The same map as `meditation_counts_by_mystery/0`, counting only active
  meditations.
  """
  def active_meditation_counts_by_mystery(opts \\ []),
    do: mystery_counts(:active_meditation_count, opts)

  defp mystery_counts(aggregate, opts) do
    Mystery
    |> Ash.Query.select([:id])
    |> Ash.Query.load(aggregate)
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.reject(&(Map.fetch!(&1, aggregate) == 0))
    |> Map.new(&{&1.id, Map.fetch!(&1, aggregate)})
  end

  @doc """
  Counts active meditations that do not belong to any meditation set.

  Archived ones are left out: a meditation deliberately taken out of
  circulation and out of its sets is finished, not unfinished.
  """
  def count_meditations_not_in_any_set(opts \\ []) do
    Meditation |> Ash.Query.for_read(:active_in_no_set) |> Ash.count!(AshOpts.take(opts))
  end

  @doc """
  Ids of active meditations with no narration that someone can actually
  reach today: they belong to at least one set that is not hidden.

  The dashboard reports on what the app and the site are serving, so a
  meditation sitting in no set, or only in sets hidden by an archived
  sibling, is not counted as missing audio. It shows up under its own
  heading instead.
  """
  def public_meditation_ids_missing_audio(opts \\ []) do
    Meditation |> Ash.Query.for_read(:public_missing_audio) |> meditation_ids(opts)
  end

  @doc """
  Ids of active meditations that have an audio filename but lack a recording
  in at least one configured voice - an import whose generation failed
  partway, or a set imported before a voice was added. Each is one
  `regenerate_audio --only-missing` away from being whole.
  """
  def meditation_ids_missing_a_voice(opts \\ []) do
    voices = Enum.map(Voices.list(), & &1.slug)

    Meditation
    |> Ash.Query.for_read(:missing_a_voice, %{voices: voices})
    |> meditation_ids(opts)
  end

  defp meditation_ids(query, opts) do
    query |> Ash.Query.select([:id]) |> Ash.read!(AshOpts.take(opts)) |> Enum.map(& &1.id)
  end

  @doc """
  Returns a map of meditation_set_id => stats for every set that has at least
  one meditation. Stats: meditation_count, audio_count (meditations with an
  audio file), archived_count.
  """
  def meditation_set_stats(opts \\ []) do
    MeditationSet
    |> Ash.Query.select([:id])
    |> Ash.Query.load([:meditation_count, :audio_count, :archived_count])
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.reject(&(&1.meditation_count == 0))
    |> Map.new(
      &{&1.id,
       %{
         meditation_count: &1.meditation_count,
         audio_count: &1.audio_count,
         archived_count: &1.archived_count
       }}
    )
  end

  ## Rosary completions (analytics)
  #
  # A completion is recorded when someone presses the button at the end of
  # the last mystery, never by arriving at it. Reaching the final screen is
  # something a crawler does for free; pressing the button is not, and the
  # numbers below are only worth reading if they mean a Rosary was prayed.

  def count_total_completions(opts \\ []), do: Ash.count!(Completion, AshOpts.take(opts))

  def count_completions_in_range(start_at, end_at, opts \\ []) do
    start_at |> completions_between(end_at) |> Ash.count!(AshOpts.take(opts))
  end

  defp completions_between(start_at, end_at) do
    Ash.Query.for_read(Completion, :in_range, %{since: start_at, until: end_at})
  end

  @doc """
  The zone the admin analytics are reported in. Days start and end here, not
  in UTC. See `LumenViae.CentralTime`.
  """
  def reporting_time_zone, do: CentralTime.zone_name()

  @doc """
  The reporting period of the last `days` days: today and the `days - 1`
  Central calendar days before it, from midnight Central on the first of
  them until `now`. Every completion figure in the console counts its
  period through this, so "Last 7 days" on the dashboard is the same count
  as the Completions page's "7 days" it links to.

  Returns `%{first:, last:, since:, until:, previous_since:}`: the first
  and last dates, the UTC bounds, and where the period of the same length
  just before it starts (it ends at `since`).
  """
  def period(days, now \\ DateTime.utc_now()) when is_integer(days) and days > 0 do
    last = now |> CentralTime.to_local() |> DateTime.to_date()
    first = Date.add(last, -(days - 1))

    %{
      first: first,
      last: last,
      since: CentralTime.day_start(first),
      until: now,
      previous_since: CentralTime.day_start(Date.add(first, -days))
    }
  end

  @doc """
  Records that somebody finished a Rosary: with the meditation set
  `meditation_set_id`, or without one (`nil`) when `context` names another
  form, or names a meditation set's and its category: a set built into an
  app, which has no id here.

  `context` describes how it was prayed and where the completion came from,
  and is entirely optional for a set - a completion with an empty context is
  still a completion, and every field below can be missing:

    * `:form` - how it was prayed, one of
      `LumenViae.Rosary.CompletionForms.slugs/0`; a meditation set when
      missing
    * `:category` - which mysteries, for a Rosary without a set
    * `:app_version` - the app's version, when an app reported it
    * `:ip` - the caller's address, used to look up a rough place and then
      truncated before it is stored. Never written down in full.
    * `:source` - `"web"`, `"ios"` or `"android"`
    * `:time_zone` - an IANA zone name reported by the client
    * `:locale` - a locale reported by the client
    * `:prayed_aloud` - whether the spoken Rosary was on
    * `:test?` - `true` for a test: checked and answered as ever, and not
      kept (`LumenViae.Rosary.Completion.DiscardTest`)

  The address travels as the action's context rather than as one of its
  inputs, and the place is filled in afterwards by a background job; see
  `LumenViae.Rosary.Completion.Stamp` for why, on both counts.

  Returns `{:ok, completion}` or `{:error, error}`: an `Ash.Error.Invalid`
  for a set that does not exist or is missing, or a value that does not fit, and an
  `Ash.Error.Forbidden` holding an `AshRateLimiter.LimitExceeded` when the
  address in `context[:ip]` has recorded too many completions this hour
  (`LumenViae.Limits.exceeded/1` finds it). The limit is on the action, so
  every surface shares one budget per address; a context with no address is
  not limited.
  """
  def record_completion(meditation_set_id, context \\ %{}, opts \\ []) when is_map(context) do
    Completion
    |> Ash.Changeset.for_create(
      :record,
      %{
        meditation_set_id: meditation_set_id,
        form: context[:form],
        category: context[:category],
        app_version: context[:app_version],
        source: context[:source],
        time_zone: context[:time_zone],
        locale: context[:locale],
        prayed_aloud: context[:prayed_aloud]
      },
      [context: %{client_ip: context[:ip], test_traffic: context[:test?] == true}] ++
        AshOpts.take(opts)
    )
    |> Ash.create()
  end

  @doc """
  The field-by-field messages of an error from one of this domain's writes,
  as `%{field => [message]}`: what the API's error envelope carries as
  `details`.
  """
  def error_details(%{errors: errors}) when is_list(errors) do
    errors
    |> Enum.flat_map(&form_errors/1)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  @doc """
  Gets completion statistics grouped by meditation set.

  Returns a list of %{set_id, set_name, category, count} maps, most
  completed first.

  ## Options

    * `:days` - only count completions from the last N days (`period/1`:
      today and the N - 1 Central days before it), so the dashboard can
      show what is being prayed *now* rather than a ranking dominated by
      whichever set has existed longest
    * `:limit` - only the first N
    * `:actor` / `:authorize?` - as everywhere in this module

  The filter, the ranking and the limit are all in the query.
  """
  def get_completions_by_set(opts \\ []) do
    range =
      case opts[:days] do
        nil -> %{since: nil, until: nil}
        days -> Map.take(period(days), [:since, :until])
      end

    MeditationSet
    |> Ash.Query.select([:id, :name, :category])
    |> Ash.Query.filter(completion_count(since: ^range.since, until: ^range.until) > 0)
    |> Ash.Query.load(completion_count: range)
    |> Ash.Query.sort(completion_count: {range, :desc}, id: :asc)
    |> then(&if(opts[:limit], do: Ash.Query.limit(&1, opts[:limit]), else: &1))
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.map(
      &%{set_id: &1.id, set_name: &1.name, category: &1.category, count: &1.completion_count}
    )
  end

  @doc """
  Gets recent completions for the dashboard.
  Returns the last N completions with set information and location data.
  """
  def get_recent_completions(limit \\ 10, opts \\ []) do
    Completion
    |> Ash.Query.for_read(:recent, %{limit: limit})
    |> Ash.Query.load(meditation_set: Ash.Query.select(MeditationSet, [:name, :category]))
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.map(fn completion ->
      %{
        id: completion.id,
        set_name: completion_title(completion),
        category: completion_category(completion),
        completed_at: completion.completed_at,
        city: completion.city,
        region: completion.region,
        country: completion.country,
        country_code: completion.country_code,
        source: completion.source
      }
    end)
  end

  @doc """
  What the console calls a completion read with its `meditation_set`: the
  set's name, or the form for a Rosary prayed without one of this server's.
  """
  def completion_title(%{meditation_set: %{name: name}}), do: name
  def completion_title(%{form: "meditation_set"}), do: "Set built into the app"
  def completion_title(%{form: form}), do: CompletionForms.label(form)

  @doc """
  The mysteries a completion read with its `meditation_set` was of: the
  set's category, or the one the client named. `nil` when neither says.
  """
  def completion_category(%{meditation_set: %{category: category}}), do: category
  def completion_category(%{category: category}), do: category

  @doc """
  Where the last `days` of Rosaries were prayed from, and on what.

  Returns `%{countries:, cities:, sources:, prayed_aloud:, located:, total:}`.

  `located` and `total` are both here on purpose. A place is attached by a
  best-effort lookup that can be switched off, rate limited, or simply
  wrong about an address, so the country list is drawn from a subset of the
  rows and the reader needs to know how large that subset is. A ranking
  covering a tenth of the completions and one covering all of them look
  identical otherwise.

  Counted by Postgres in grouped queries (`Completion`'s `:place_counts`).
  """
  def completion_locations(days, opts \\ []) when is_integer(days) and days > 0 do
    Completion
    |> Ash.ActionInput.for_action(:place_counts, Map.take(period(days), [:since, :until]))
    |> Ash.run_action!(AshOpts.take(opts))
  end

  @doc """
  Gets completion count for the last N days, today included (`period/1`).
  """
  def count_completions_last_days(days, opts \\ []) when is_integer(days) and days > 0 do
    %{since: since, until: until} = period(days)
    count_completions_in_range(since, until, opts)
  end

  @doc """
  Gets completion count for today, where today ends at midnight in the
  reporting zone rather than at midnight UTC - which, for a Central-time
  reader, used to roll the day over at six in the evening.
  """
  def count_completions_today(opts \\ []) do
    count_completions_in_range(
      CentralTime.day_start(CentralTime.today()),
      DateTime.utc_now(),
      opts
    )
  end

  @doc """
  Headline completion figures, each period (`period/1`) paired with the
  period of the same length just before it, so the dashboard can show
  movement rather than a number with nothing to compare it to.

  Returns `%{total:, today:, last_7:, previous_7:, last_30:, previous_30:,
  active_sets_30:}`, from one aggregate query with a filtered count each.
  """
  def completion_summary(opts \\ []) do
    now = DateTime.utc_now()
    [today, week, month] = Enum.map([1, 7, 30], &period(&1, now))

    current = fn %{since: since} ->
      [query: [filter: Ash.Expr.expr(completed_at >= ^since and completed_at <= ^now)]]
    end

    previous = fn %{previous_since: since, since: until} ->
      [query: [filter: Ash.Expr.expr(completed_at >= ^since and completed_at < ^until)]]
    end

    Completion
    |> Ash.aggregate!(
      [
        {:total, :count, []},
        {:today, :count, current.(today)},
        {:last_7, :count, current.(week)},
        {:previous_7, :count, previous.(week)},
        {:last_30, :count, current.(month)},
        {:previous_30, :count, previous.(month)},
        {:active_sets_30, :count, [field: :meditation_set_id, uniq?: true] ++ current.(month)}
      ],
      AshOpts.take(opts)
    )
  end

  @doc """
  A dense daily series for the trailing N days, oldest first, as
  `[%{date: %Date{}, count: integer}]`.

  Days with no completions are filled in with zero: a chart that silently
  drops empty days draws a flat line through a week nobody prayed.

  Counted per day by Postgres in the reporting zone (`Completion`'s
  `:daily_counts`, bucketed as its `local_day` calculation is).
  """
  def completions_by_day(days, opts \\ []) when is_integer(days) and days > 0 do
    %{first: first, since: since, until: until} = period(days)

    counted =
      Completion
      |> Ash.ActionInput.for_action(:daily_counts, %{
        since: since,
        until: until,
        time_zone: reporting_time_zone()
      })
      |> Ash.run_action!(AshOpts.take(opts))
      |> Map.new(&{&1.date, &1.count})

    Enum.map(0..(days - 1), fn offset ->
      date = Date.add(first, offset)
      %{date: date, count: Map.get(counted, date, 0)}
    end)
  end

  @doc """
  The console's Completions screen: every completion in the last `days`
  (`period/1`; or ever, for `nil`) that matches `filters`, counted every way
  the screen breaks them down.

  `filters` takes `:set_id`, `:source`, `:country_code` and `:prayed_aloud`;
  a missing or nil one does not narrow.

  Returns `%{total, period_total, located, elapsed_days, by_day, sets, forms,
  sources, prayed_aloud, countries, country_options, cities, hours,
  recent}`:

    * `period_total` - the period's completions with no other filter
    * `elapsed_days` - how much of the period has passed, in days, today
      counted only as far as it has gone; `nil` for all time
    * `by_day` - a dense daily series, as `completions_by_day/2`, for a
      period of a year or less; `nil` for all time
    * `sets` - `[%{set_id, set_name, category, count}]`, most prayed first
    * `forms` - frequencies by form; `sets` counts only the Rosaries
      prayed with a set, so the two need not add up to the same total
    * `sources`, `prayed_aloud` - frequencies, `nil` for not recorded
    * `countries`, `cities` - as `completion_locations/2`
    * `country_options` - the countries with every filter but the country
    * `hours` - `%{0..23 => count}`, the hour of day in the reporting zone
    * `recent` - the newest 25 rows, each with its set's name and
      category

  Counted by Postgres in grouped queries (`Completion`'s `:report_counts`),
  so a long period costs no more memory than a short one; only the newest
  25 rows are read.
  """
  def completion_report(days, filters, opts \\ []) when is_nil(days) or days > 0 do
    period = days && period(days)
    ash_opts = AshOpts.take(opts)

    narrowing = %{
      meditation_set_id: filters[:set_id],
      source: filters[:source],
      country_code: filters[:country_code],
      prayed_aloud: filters[:prayed_aloud]
    }

    counts =
      Completion
      |> Ash.ActionInput.for_action(
        :report_counts,
        Map.merge(narrowing, %{
          since: period && period.since,
          time_zone: reporting_time_zone()
        })
      )
      |> Ash.run_action!(ash_opts)

    recent =
      Completion
      |> Ash.Query.for_read(:report, Map.put(narrowing, :since, period && period.since))
      |> Ash.Query.load(meditation_set: Ash.Query.select(MeditationSet, [:name, :category]))
      |> Ash.Query.limit(25)
      |> Ash.read!(ash_opts)

    Map.merge(counts, %{
      sets: with_set_names(counts.sets, ash_opts),
      elapsed_days: period && elapsed_days(period),
      by_day: period && days <= 366 && dense_days(counts.by_day, period),
      recent: recent
    })
  end

  # Each counted set with its name and category, in the counted order.
  defp with_set_names([], _ash_opts), do: []

  defp with_set_names(counted, ash_opts) do
    ids = Enum.map(counted, & &1.set_id)

    names =
      MeditationSet
      |> Ash.Query.filter(id in ^ids)
      |> Ash.Query.select([:id, :name, :category])
      |> Ash.read!(ash_opts)
      |> Map.new(&{&1.id, &1})

    Enum.map(counted, fn %{set_id: id} = row ->
      set = Map.fetch!(names, id)
      Map.merge(row, %{set_name: set.name, category: set.category})
    end)
  end

  # The whole days before today, and today as far as it has gone.
  defp elapsed_days(%{first: first, last: last, until: now}) do
    today = DateTime.diff(now, CentralTime.day_start(last)) / 86_400
    Date.diff(last, first) + Kernel.min(Kernel.max(today, 0.0), 1.0)
  end

  # The period's days, oldest first, with a zero for every day nothing was
  # prayed.
  defp dense_days(counted, %{first: first, last: last}) do
    Enum.map(Date.range(first, last), &%{date: &1, count: Map.get(counted, &1, 0)})
  end

  ## What scripts left in the figures

  @doc """
  The completions and devotion counts a script or a test left behind, as
  `LumenViae.Rosary.ScriptedCounts.list/2` finds them.
  """
  defdelegate list_scripted_counts(prefixes, opts), to: LumenViae.Rosary.ScriptedCounts, as: :list

  @doc "Deletes what `list_scripted_counts/2` found. There is no way back."
  defdelegate delete_scripted_counts(found, opts),
    to: LumenViae.Rosary.ScriptedCounts,
    as: :delete

  ## Page views

  @doc """
  Counts one view of the website page at `path`, a route's template
  (`/mysteries/:category`). Returns `:ok` at once: the count is held in
  memory and written a few seconds later (`PageViewTally.Buffer`).

  `view` takes `:referrer` (the `Referer` header), `:params` (the page's
  query, for its campaign tags), `:own_hosts` (hosts that are not a
  referrer) and `:ip`, which is used for the hourly limit and never kept.
  """
  def count_page_view(path, view) when is_binary(path) and is_map(view) do
    if within_page_view_limit?(view[:ip]) do
      view[:referrer]
      |> Origin.new(view[:params] || %{}, view[:own_hosts] || [])
      |> Map.merge(%{day: CentralTime.today(), path: path})
      |> Buffer.count()
    end

    :ok
  end

  defp within_page_view_limit?(ip) when is_binary(ip) do
    limit = Limits.page_view(ip)
    match?({:allow, _count}, Limits.Backend.hit(limit[:key], limit[:per], limit[:limit]))
  end

  defp within_page_view_limit?(_no_address), do: true

  @doc """
  Writes the page views counted so far, rather than waiting for the next
  few seconds' write. Returns how many, or `{:error, reason}`.
  """
  def flush_page_views, do: Buffer.flush()

  @doc "The page view buffer's child spec, for the supervision tree."
  def page_view_buffer, do: {Buffer, []}

  ## The Prayer Book

  @doc """
  Whether the Prayer Book is in the database and so can be edited; until
  then the file that ships with the server is served.
  """
  def prayer_book_open?(opts \\ []), do: Book.open?(AshOpts.take(opts))

  @doc """
  Brings the shipped Prayer Book into the database, once. Returns
  `{:ok, counts}` by section, or `{:error, :already_open}`.
  """
  def open_prayer_book(opts \\ []), do: opts |> AshOpts.take() |> Book.open()

  @doc """
  Gives the Prayer Book's Spanish a new date when this release ships other
  words than the last did, so every device takes them. Run before each
  release starts.
  """
  def date_prayer_book_spanish(opts \\ []), do: opts |> AshOpts.take() |> Book.date_spanish()

  ## History
  #
  # Every change to a mystery, meditation, set, author, painting, painting
  # assignment or entry of the Prayer Book is a version row
  # (AshPaperTrail), holding the whole record as it stood after the change.
  # These are the console's way in to them: a record's versions, newest
  # first, and putting one back.

  @versioned [
    Mystery,
    Meditation,
    MeditationSet,
    Author,
    Painting,
    PaintingAssignment,
    BookPrayer,
    BookChapter,
    BookOrder,
    BookAntiphon,
    BookNovena
  ]

  # A meditation edited every day for a year is still one panel, not a
  # page of its own.
  @history_limit 50

  @doc """
  The versions of `record` (one of the resources above), newest
  first, at most #{@history_limit}, as
  `[%{id, action, type, at, by, snapshot}]`: the action's name and type, when,
  the email of the admin who made it (`nil` for an operator's shell or a
  change made before that was recorded), and the record as it stood after
  the change, keyed by field name.

  Admin only: the version resources' policies refuse everyone else.
  """
  def list_history(%resource{id: id}, opts \\ []) when resource in @versioned do
    resource
    |> version_resource()
    |> Ash.Query.filter(version_source_id == ^id)
    |> Ash.Query.sort(version_inserted_at: :desc, id: :desc)
    |> Ash.Query.limit(@history_limit)
    |> Ash.Query.load(:admin)
    |> Ash.read!(AshOpts.take(opts))
    |> Enum.map(fn version ->
      %{
        id: version.id,
        action: version.version_action_name,
        type: version.version_action_type,
        at: version.version_inserted_at,
        by: version.admin && to_string(version.admin.email),
        snapshot: version.changes
      }
    end)
  end

  # Accepted by an update action but never put back by a restore. A
  # meditation's audio filename and the filename its import named point at
  # S3 objects, which a version does not restore: undoing a text edit must
  # not point the app at a recording that may no longer exist. The
  # narration annotations are the pipeline's, written for the text they
  # sit beside, and the update resets them when the text changes.
  @not_restored ~w(audio_url narration_filename tts_annotations)

  @doc "The fields a version may hold that `restore_version/3` never puts back."
  def fields_never_restored, do: @not_restored

  @doc """
  The fields of `record` that `restore_version/3` puts back: the ones its
  update action accepts, by name, less the storage pointers and pipeline
  fields no snapshot should overwrite (a meditation's `audio_url`,
  `narration_filename` and `tts_annotations`). Anything else in a snapshot
  (an archive date, a set's artwork) has its own action and is left as it
  is.
  """
  def restorable_fields(%resource{}) when resource in @versioned do
    resource
    |> Info.primary_action!(:update)
    |> Map.fetch!(:accept)
    |> Enum.map(&to_string/1)
    |> Enum.reject(&(&1 in @not_restored))
  end

  @doc """
  Puts `record` back as it stood in one of its versions, through its own
  update action, so the restore is checked like any edit and is itself a
  new version that can be undone.

  Only the fields the update action accepts are restored (see
  `restorable_fields/1`). Returns `{:ok, record}` or `{:error, error}`; a
  version of another record is not found.
  """
  def restore_version(%resource{id: id} = record, version_id, opts \\ [])
      when resource in @versioned do
    ash_opts = AshOpts.take(opts)

    with {:ok, version} <- Ash.get(version_resource(resource), version_id, ash_opts),
         :ok <- same_record(version, id) do
      params = Map.take(version.changes, restorable_fields(record))

      record
      |> Ash.Changeset.for_update(:update, params, ash_opts)
      |> Ash.update()
    end
  end

  # Another record's version is not found, as far as this record goes.
  defp same_record(%{version_source_id: id}, id), do: :ok

  defp same_record(version, _id) do
    {:error, NotFound.exception(resource: version.__struct__, primary_key: version.id)}
  end

  defp version_resource(resource), do: Module.concat(resource, Version)
end
