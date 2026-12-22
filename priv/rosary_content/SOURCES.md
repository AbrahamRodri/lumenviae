# Sources of the Spanish prayers

`es/prayers.json` holds the Rosary's prayers in Spanish. Each text is
copied from an official Church source, not translated by us, except the
one Abraham supplied (below). When no Spanish text could be found, the
prayer is left out of the file and served in English.

| Prayer (`id`) | Source |
|---|---|
| `sign_of_cross` | [1] "Señal de la Cruz" |
| `apostles_creed` | [1] "Símbolo de los Apóstoles" (the Creed section) |
| `our_father` | [1] "Padre nuestro" |
| `hail_mary` | [1] "Ave María" |
| `glory_be` | [1] "Gloria al Padre" |
| `fatima_prayer` | [3] "¿Cómo se reza el rosario?", the second ejaculation after each decade |
| `hail_holy_queen` | [1] "Salve Regina", with the versicle and response from [1] "Rosario" ("Ruega por nosotros, Santa Madre de Dios...") |
| `rosary_closing_prayer` | [1] "Rosario", the first "Oremos" ("Oh Dios, cuyo Hijo...") |
| `act_of_contrition` | [1] "Acto de Contrición", the first form (the one that pairs with the Latin "Deus meus, ex toto corde"), not the "tradición española" form |
| `memorare` | [1] "Acordaos" |
| `st_michael_prayer` | [2] |
| `sorrows_closing_prayer` | Supplied by Abraham, 3 Nov 2026, with the opening versicle and one phrase translated by the team (below). |

1. *Compendio del Catecismo de la Iglesia Católica*, Apéndice A, "Oraciones
   comunes" (Libreria Editrice Vaticana, 2005), on
   [vatican.va](https://www.vatican.va/archive/compendium_ccc/documents/archive_2005_compendium-ccc_sp.html).
2. Vatican News (Dicastery for Communication), "Oraciones: San Miguel
   Arcángel", on
   [vaticannews.va](https://www.vaticannews.va/es/oraciones/san-miguel-arcangel.html).
3. Santuario de Fátima, "Rosario", on
   [fatima.pt](https://www.fatima.pt/es/pages/rosario).

All three were read on 2 November 2026.

## What was changed from the source

- Line breaks are ours, so that each prayer shows on screen like the
  English.
- A final period is added where the source ends a prayer with "Amén" and
  no period.
- `apostles_creed`: "que fue concebido" is lowercase. The source has "Que"
  at the start of a printed line in the middle of the sentence.
- `rosary_closing_prayer`: the source's "Oremos" is written `[Oremos.]`,
  the way the English and Latin mark a rubric.
- `fatima_prayer`: the stray comma in the source's "Oh Jesús, mío" is
  removed, and its two lines are joined by a line break instead of "/",
  so the second line's "Lleva" is lowercase ("lleva").
  The source has no "Amén", so neither does the text.

## Supplied by Abraham, completed by the team

- `sorrows_closing_prayer`: Abraham supplied the prayer's text on 3 Nov
  2026 ("this is what i found"; the same text is on rezarconfe.com,
  credited there to devocionario.com). No Spanish text from the Servite
  Order, the Holy See or a bishops' conference had been found.
  - Lines 4 to 9 are his text word for word, except the phrase "ahora y
    en la hora de nuestra muerte," at the end of line 4. Line breaks are
    ours, and a final period is added after "Amén".
  - Translated by the team (AI), because Abraham asked that the Spanish
    "Match the English": the opening versicle (lines 1 to 3, "Ruega por
    nosotros, Virgen dolorosísima, / para que seamos dignos de alcanzar
    las promesas de Cristo. / [Oremos.]") and "ahora y en la hora de
    nuestra muerte,". They follow the official wording in [1]: the Salve
    Regina's versicle ("Ruega por nosotros, Santa Madre de Dios, para que
    seamos dignos de alcanzar las promesas...") and the Ave María
    ("ahora y en la hora de nuestra muerte"). The versicle was checked
    against the Latin ("Ora pro nobis, Virgo dolorosissima, ut digni
    efficiamur promissionibus Christi").
  - Title: no official source names the prayer in Spanish, so "Oración
    final de los Siete Dolores" is the team's wording, after the English
    "Closing Prayer of the Seven Sorrows".

## Not found

- The longer Spanish custom of the Sign of the Cross ("Por la señal de la
  Santa Cruz, de nuestros enemigos líbranos, Señor, Dios nuestro") is not
  in the Compendium, so only "En el nombre del Padre..." is used.

# Sources of the mysteries' names and fruits

`es/mysteries.json` holds the Spanish names of the mysteries, their
fruits, and the names of the five sets. `lang=es` serves them in the
`mysteries` and `categories` sections. Anything the file does not hold
stays English: each mystery's description, key verse and spoken
announcement, and every set's other labels.

## Names: copied from official sources

- The 20 mysteries of the Joyful, Luminous, Sorrowful and Glorious sets,
  and the sets' titles ("Misterios gozosos" and the rest): [1] "Rosario",
  word for word. The list's numbers and final periods are left out.
- The sets' short names ("Gozosos", "Luminosos", "Dolorosos",
  "Gloriosos") are the second word of those titles, capitalized because
  they stand alone.
- The Seven Sorrows: [4], where Pope Francis names the seven sorrows one
  by one. Each name is his phrase, with an article added where it starts
  the name. The third is "Los tres días de angustia cuando el niño se
  quedó en el templo", from his "esos tres días de angustia cuando el
  niño se quedó en el templo".
4. Pope Francis, morning meditation in the chapel of the Domus Sanctae
   Marthae, 3 April 2020, "La Dolorosa, discípula y madre", on
   [vatican.va](https://www.vatican.va/content/francesco/es/cotidie/2020/documents/papa-francesco-cotidie_20200403_l-addolorata-discepola-emadre.html),
   read on 2 November 2026.

## The team's translations

### The Seven Sorrows set's names

"Siete Dolores" (`name`) and "Los siete dolores de María"
(`devotion_title`, for the English "Seven Sorrows of Mary") are the
team's translation. [4] names the devotion ("los “siete dolores”", "los
dolores de María") but gives it no title.

### Fruits

No official Church list of the mysteries' fruits was found; the fruits
are a devotional custom, not a liturgical text. All 27 Spanish fruits
are the team's own translation of the English fruits, in the usual
words of Spanish prayer books ("Humildad", "Amor al prójimo", "Dolor de
los pecados"; "Fortaleza", the traditional word, for "Moral Courage").
They are covered by the app's notice that some words are
translated with AI.

## Not in this file

- Descriptions: the team would have to write them, so they wait for
  Abraham's decision.
- Key verses: a Spanish Bible translation is needed. Torres Amat (1825)
  and Scío are in the public domain; any modern translation needs its
  publisher's licence.

# Sources of the daily quotations

`es/quotes.json` holds the 17 daily quotations in Spanish, in the order
and with the authors of `quotes.json`. Abraham's rule for the rest of the
content: "the rest if you can easily get it translated yes go ahead add
it". A quote's Spanish is the author's own words where they wrote in
Spanish, a Church or a published Spanish version where one says what the
English says, and otherwise the team's translation, marked
`ai_translated`.

| # | Author | Spanish |
|---|---|---|
| 0 | St. Pius X | the team's translation |
| 1 | Bl. Pius IX | the team's translation |
| 2 | St. Padre Pio | the team's translation |
| 3 | Bl. Alan de la Roche | the team's translation |
| 4 | Pope Adrian VI | the team's translation |
| 5 | Our Lady of Fatima | the team's translation, after the Shrine of Fatima's account of 13 May 1917 ([fatima.pt](https://www.fatima.pt/es/pages/narrativa-de-las-apariciones-de-fatima)), which adds "y el fin de la guerra", not in the English |
| 6 | Bl. Alan de la Roche | the team's translation |
| 7 | Our Lady of Fatima | the team's translation; the Shrine's account of 13 October 1917 gives it in indirect speech |
| 8 | St. Louis de Montfort | the team's translation |
| 9 | St. Louis de Montfort | the team's translation |
| 10 | St. Louis de Montfort | the team's translation |
| 11 | St. Padre Pio | the team's translation |
| 12 | St. Padre Pio | [Ascension Press](https://ascensionpress.com/es/blogs/articles/tips-and-saintly-wisdom-for-praying-the-rosary-well), Spanish |
| 13 | Bl. Fulton J. Sheen | the team's translation (the Spanish edition is not online) |
| 14 | St. Francis de Sales | the team's translation |
| 15 | Bl. Pius IX | the team's translation |
| 16 | Pope Leo XIII | the team's translation |

With `lang=es` each quote also names its author as Spanish speakers do
(San Pío X, Beato Pío IX, San Pío de Pietrelcina, Beato Alano de la
Rupe, Papa Adriano VI, Nuestra Señora de Fátima, San Luis María Grignion
de Montfort, Beato Fulton J. Sheen, San Francisco de Sales, Papa León
XIII), and a cited work by its Spanish title: "13 de octubre de 1917",
"El secreto del Rosario" and "El primer amor del mundo".

Changes to the copied texts: quotation marks and a leading dash removed,
and a final period added. Our Lady speaks to the children in ustedes;
the rest use tú.

Fulton J. Sheen's quote (13) stays, with its credit only in the app's
sources and credits, not under the quote: Abraham, 5 November 2026, "keep
it credit in the credit menu only". *The World's First Love* (1952) is
under copyright (Sheen died in 1979), quoted briefly with credit. Its
entry in `quotes.json` carries `"credit_in_credits_only": true`, which
the api serves on that quote in English and Spanish. It was taken out on
21 December 2026 for want of permission and put back the next day:
Abraham, 22 December 2026, "sheen quote and his image is fine".

Noticed while sourcing, not changed in the English: 2 is
elsewhere credited to Pius XI, 3 is Montfort's own words in *The Secret
of the Rosary*, and 1 is often credited to Pius X.

Four quotations were removed from both files on 4 November 2026, as the
iOS app removed them in October 2026: their words are still under
copyright. They were Sr. Lucia of Fatima ("There is no problem, I tell
you..."), St. Josemaría Escrivá's two (*Surco* 475 and *Camino* 558) and
Ven. Patrick Peyton ("The family that prays together stays together").
The note that the first Escrivá line was *Furrow*, not *The Way*, went
with them. The numbers above are the remaining quotations' places.
