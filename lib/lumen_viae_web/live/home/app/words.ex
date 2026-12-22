defmodule LumenViaeWeb.Live.Home.App.Words do
  @moduledoc """
  The app page's words, in English and in Spanish, with the counts the
  library holds. The headlines are the App Store art's (Abraham, 14 Dec
  2026), each in two lines: the second is set in gold italic. Say only
  what the app does: the Missal and the chants are in Latin and English,
  and a quotation is shown only in the language it was written in.
  """

  @doc "The page's words in `lang` (`:en` or `:es`), with the library's `counts`."
  def for(:es, %{chants: chants, prayers: prayers}) do
    %{
      title: "Lumen Viae para iPhone",
      description:
        "El Rosario en el iPhone: las meditaciones de los santos leídas para ti, el Rosario bíblico, el canto, las Horas y la Misa del día.",
      og_alt: "Pantallas de la app Lumen Viae para iPhone sobre un fondo azul noche",
      kicker: "Lumen Viae para iPhone",
      h1: {"El Santo Rosario,", "con los santos"},
      lede:
        "Sus meditaciones sobre cada misterio, y el Rosario entero rezado contigo, cuenta por cuenta.",
      free: "Gratis, sin cuenta",
      # Apple's own badge in Spanish (Mexico), kept as downloaded.
      badge: %{
        src: "/images/app/app-store-badge-es.svg",
        alt: "Descárgalo en el App Store",
        width: 168,
        height: 56
      },
      fan_label: "Los misterios del Rosario",
      fan: ["Luminosos", "Gozosos", "Dolorosos", "Gloriosos"],
      proof: [
        "#{chants} cantos",
        "#{prayers} oraciones",
        "El Misal de 1962",
        "Consagración en 33 días"
      ],
      saints_kicker: "Meditaciones",
      saints_title: {"Palabras de", "los santos"},
      saints_body: "Una lectura breve para cada misterio, leída u oída.",
      saints: [
        {"augustine", "San Agustín"},
        {"aquinas", "Santo Tomás de Aquino"},
        {"sheen", "Beato Fulton J. Sheen"},
        {"liguori", "San Alfonso María de Ligorio"},
        {"emmerich", "Beata Ana Catalina Emmerick"}
      ],
      # Sheen wrote in English, and a translation is never invented.
      quote: nil,
      bands: [
        %{
          id: "aloud",
          kicker: "Rezado en voz alta",
          title: {"Cada oración", "rezada contigo"},
          body: "Las cuentas siguen la voz, una a una."
        },
        %{
          id: "chant",
          kicker: "Canto gregoriano",
          title: {"Canta con", "la Iglesia"},
          body: "#{chants} cantos, con la partitura que sigue la voz."
        },
        %{
          id: "hours",
          kicker: "La Misa y las Horas",
          title: {"Reza con", "toda la Iglesia"},
          body: "El Misal de 1962 y el Oficio Divino, cada día."
        },
        %{
          id: "prayers",
          kicker: "Libro de oraciones",
          title: {"Las oraciones", "de la Iglesia"},
          body: "#{prayers} oraciones, del Ángelus a las Letanías lauretanas."
        }
      ],
      hours: ~w(Maitines Laudes Prima Tercia Sexta Nona Vísperas Completas),
      hours_label: "Las ocho horas del día, de Maitines a Completas",
      score_alt: "La partitura de la Salve Regina en notación gregoriana, con su letra en latín.",
      tiles_kicker: "Y alrededor del Rosario",
      tiles_title: {"La oración de la Iglesia,", "en tu bolsillo"},
      tiles: [
        {"El Rosario bíblico", "Un versículo de la Escritura antes de cada Avemaría."},
        {"Aprende un canto", "Escucha, lee y canta a la par, y luego por tu cuenta."},
        {"Un Rosario cantado", "Todas las oraciones del Rosario, cantadas en latín."},
        {"Novenas", "Un día a la vez; la app lleva tu día."},
        {"Consagración", "Los 33 días de san Luis María."},
        {"Sin conexión, sin cuenta", "Reza sin internet y sin registrarte."}
      ],
      close_title: {"Comienza el Rosario", "de hoy"},
      close_body: "La app se abre en los misterios de hoy. Un toque, y estás rezando.",
      pause: "Pausar",
      play: "Reproducir",
      clips: %{
        "c1-player" =>
          "La app reza el primer misterio glorioso, la Resurrección, bajo su pintura.",
        "c6-hours" => "Las Horas de oración de hoy, con la hora presente iluminada.",
        "c7-prayers" => "El libro de oraciones se abre en el Ángelus, bajo su pintura.",
        "c3-beads" => "Avemarías de la Asunción contadas en la app, una cuenta a la vez.",
        "c5-chant" => "La Salve Regina abierta en la app, la partitura iluminada línea por línea."
      },
      clip_names: %{"c1-player" => "c1-player-es", "c7-prayers" => "c7-prayers-es"}
    }
  end

  def for(_en, %{chants: chants, prayers: prayers}) do
    %{
      title: "Lumen Viae for iPhone",
      description:
        "The Rosary on iPhone: meditations from the saints read to you, the Scriptural Rosary, the Audio Rosary, with chant, the Hours and the Mass of the day.",
      og_alt: "Three screens of the Lumen Viae iPhone app on a night-blue ground",
      kicker: "Lumen Viae for iPhone",
      h1: {"The Holy Rosary,", "with the saints"},
      lede:
        "Their meditations on every mystery, and the whole Rosary said with you, bead by bead.",
      free: "Free, no account",
      badge: %{
        src: "/images/app/app-store-badge.svg",
        alt: "Download on the App Store",
        width: 168,
        height: 56
      },
      fan_label: "The mysteries of the Rosary",
      fan: ["Luminous", "Joyful", "Sorrowful", "Glorious"],
      proof: [
        "#{chants} chants",
        "#{prayers} prayers",
        "The 1962 Missal",
        "A 33-day consecration"
      ],
      saints_kicker: "Meditations",
      saints_title: {"Words of", "the saints"},
      saints_body: "A short reading for each mystery, read or heard.",
      saints: [
        {"augustine", "St. Augustine"},
        {"aquinas", "St. Thomas Aquinas"},
        {"sheen", "Bl. Fulton J. Sheen"},
        {"liguori", "St. Alphonsus Liguori"},
        {"emmerich", "Bl. Anne Catherine Emmerich"}
      ],
      # Verbatim from his meditation on the fourth Sorrowful Mystery, as
      # the app shows it. Abraham, 22 December 2026: "sheen quote and his
      # image is fine".
      quote: %{
        from: "The Carrying of the Cross",
        text: "Any cross would be easy to bear if we could only tailor it to fit ourselves.",
        by: "Blessed Fulton J. Sheen"
      },
      bands: [
        %{
          id: "aloud",
          kicker: "Prayed aloud",
          title: {"Every prayer", "said with you"},
          body: "The beads follow the voice, bead by bead."
        },
        %{
          id: "chant",
          kicker: "Gregorian chant",
          title: {"Sing with", "the Church"},
          body: "#{chants} chants, the score following the voice."
        },
        %{
          id: "hours",
          kicker: "Mass and the Hours",
          title: {"Pray with", "the whole Church"},
          body: "The 1962 Missal and the Divine Office, each day."
        },
        %{
          id: "prayers",
          kicker: "The prayer book",
          title: {"The prayers", "of the Church"},
          body: "#{prayers} prayers, from the Angelus to the Litany of Loreto."
        }
      ],
      hours: ~w(Matins Lauds Prime Terce Sext Nones Vespers Compline),
      hours_label: "The eight hours of the day, from Matins to Compline",
      score_alt: "The Salve Regina's score in chant notation, with its Latin words.",
      tiles_kicker: "And around the Rosary",
      tiles_title: {"The Church's prayer,", "in your pocket"},
      tiles: [
        {"The Scriptural Rosary", "A verse of Scripture before each Hail Mary."},
        {"Learn a chant", "Listen, read along, sing along, then on your own."},
        {"A Sung Rosary", "Every prayer of the Rosary, sung in Latin."},
        {"Novenas", "One day at a time; the app keeps your day."},
        {"Consecration", "The 33 days of St. Louis de Montfort."},
        {"Offline, no account", "Pray without a connection, and with nothing to sign up for."}
      ],
      close_title: {"Begin today's", "Rosary"},
      close_body: "The app opens on today's mysteries. One tap, and you are praying.",
      pause: "Pause",
      play: "Play",
      clips: %{
        "c1-player" =>
          "The app praying the Second Glorious Mystery, the Ascension, under its painting.",
        "c6-hours" => "Today's Hours of Prayer, with the hour it is now lit.",
        "c7-prayers" => "The prayer book opening The Angelus under its painting.",
        "c3-beads" => "Hail Marys of the Assumption counted in the app, one bead at a time.",
        "c5-chant" => "The Salve Regina open in the app, its score lighting line by line."
      },
      clip_names: %{}
    }
  end
end
