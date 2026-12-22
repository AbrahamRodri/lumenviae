# CSV Import Guide for Meditations

## Overview

The CSV import feature allows administrators to batch create meditations by uploading a CSV file. This is particularly useful for importing meditation collections from various authors or sources.

## Accessing the Feature

1. Navigate to the Admin Dashboard at `/admin`
2. Click on "Import Meditations (CSV)" in the Meditations Management section
3. Or go directly to `/admin/meditations/import`

## CSV File Format

Your CSV file must include the following columns:

### Required Columns

- **mystery_name** - The exact name of the mystery (e.g., "The Annunciation")
  - Must match an existing mystery in the database exactly
- **content** - The meditation text/content

### Optional Columns

- **title** - A title for the meditation (optional)
- **author** - The author of the meditation (e.g., "Bishop Fulton J. Sheen")
- **source** - The source of the meditation (e.g., "The Fifteen Mysteries of the Rosary")
- **audio_filename** - The filename for the audio file (e.g., "joyful_1_annunciation.mp3")
  - When provided, each narration voice is recorded with ElevenLabs (see
    "Narration Voices" below), as a background job enqueued once the row is
    written (see "Audio Processing During Import")
  - Each voice's recording is uploaded to S3 at `voices/<voice>/<audio_filename>`
  - If a voice's recording fails, the meditation still exists and the
    missing voice can be filled in later with `regenerate_audio --only-missing`

### Meditation Set Columns

All optional, and all describing the set rather than the row's meditation.
Put the same set columns on every row that belongs to the set; the set is
found or created once, from the first row that names it.

- **set_name** - find-or-create a set with this name and attach the row's
  meditation to it
- **set_category** - required when the set does not exist yet: one of
  joyful, sorrowful, glorious, luminous, seven_sorrows
- **set_description** - what the set is, shown under its name in the picker
- **set_author** - the set's own byline, e.g. "Bl. Anne Catherine Emmerich"
  - Leave it out and the byline is derived from the set's meditations, but
    only when every one of them agrees. A set of four Emmerich passages and
    one Liguori shows no byline unless you write one here.
- **set_source** - the work the set is drawn from, e.g. "The Dolorous
  Passion of Our Lord Jesus Christ"
- **set_labels** - pipe-separated labels from the managed vocabulary
  (Intentions, Saints, Scriptural, Contemplative, Considerations)
  - Order matters: the first label is the set's primary group in the picker
  - At most three, and at most one of Contemplative or Considerations
- **order** - the meditation's position within the set; when omitted, rows
  are appended after the set's current highest order

Every set column except `set_name` is used **only when the set is created**.
Importing more rows into a set that already exists will not change its
description, byline or labels - edit those in the admin instead.

There is no column for artwork: a CSV cannot carry the bytes. Upload a
painting on the set's admin page.

## Available Mystery Names

The following mystery names are available (must match exactly):

**Joyful Mysteries:**
- The Annunciation
- The Visitation
- The Nativity
- The Presentation
- The Finding in the Temple

**Sorrowful Mysteries:**
- The Agony in the Garden
- The Scourging at the Pillar
- The Crowning with Thorns
- The Carrying of the Cross
- The Crucifixion

**Glorious Mysteries:**
- The Resurrection
- The Ascension
- The Descent of the Holy Spirit
- The Assumption
- The Coronation

**Luminous Mysteries:**
- The Baptism in the Jordan
- The Wedding at Cana
- The Proclamation of the Kingdom
- The Transfiguration
- The Institution of the Eucharist

**Seven Sorrows:**
- The Prophecy of Simeon
- The Flight into Egypt
- The Loss of Jesus in the Temple
- Mary Meets Jesus Carrying the Cross
- The Crucifixion
- Jesus Taken Down from the Cross
- The Burial of Jesus

These are the iOS app's names. Since 4 October 2026 the database holds
them too: the migration `align_mystery_names_with_the_app` renamed the six
that differed (The Coronation of Mary, The Baptism of Jesus, Mary Meets
Jesus on the Way to Calvary, Jesus Dies on the Cross, Mary Receives the
Dead Body of Jesus in Her Arms, Jesus is Placed in the Tomb). A CSV
written with an old name is refused with "mystery not found"; use the new
one.

Two mysteries share a name: The Crucifixion is the fifth Sorrowful
Mystery and the fifth sorrow of the Seven Sorrows. A row naming it is
matched by its set's category: the row's `set_category`, or else the
category of the existing set its `set_name` names. A row that says
neither is refused with "mystery name 'The Crucifixion' is in more than
one category; add set_category", and the preview shows the same error.

Note: the database is the source of truth, because `mystery_name` has to
match a stored name character for character. `priv/repo/seeds.exs` is kept
in step with it, but if this list ever disagrees with what is deployed,
trust the database (on the Droplet, in a shell set up as docs/PROD_ACCESS.md, "Opening the shell", says):

```
docker compose exec app /app/bin/lumen_viae rpc \
  'LumenViae.Rosary.list_mysteries!() |> Enum.each(&IO.puts(&1.name))'
```

## Sample CSV File

A sample CSV file is provided at `priv/repo/sample_meditations.csv` with three example meditations from Bishop Fulton J. Sheen.

### Example Format

```csv
mystery_name,title,content,author,source,audio_filename
The Annunciation,,"In the Annunciation, the birth of the Son of God...",Bishop Fulton J. Sheen,The Fifteen Mysteries of the Rosary,joyful_1_annunciation.mp3
The Visitation,,"The first miracle worked by our Lord...",Bishop Fulton J. Sheen,The Fifteen Mysteries of the Rosary,joyful_2_visitation.mp3
```

Note: The audio_filename column is optional. You can omit it entirely or leave it empty for meditations that don't need audio.

## Using the Import Feature

1. Prepare your CSV file following the format above
2. Navigate to `/admin/meditations/import`
3. Click "Click to upload CSV file" or drag and drop your CSV file
4. Review the file details shown
5. Click "Import Meditations" to begin the import
6. The system will display:
   - Success messages for meditations that were created
   - Error messages for any meditations that failed validation
   - A Narration panel listing every recording the import queued, each
     turning Recorded (or Failed, with the reason) as its job finishes.
     The recordings carry on if you leave the page; all of them are also
     at `/admin/jobs`

## Validation Rules

The file itself is validated before any rows are processed:

- The header row must include `mystery_name` and `content`
- Unknown or duplicate column names are rejected (they are usually typos
  that would otherwise be silently ignored)
- A UTF-8 BOM (added by some spreadsheet exports) is tolerated
- Fully blank rows are skipped

Each row is then validated against the following rules:

- `content` is required and cannot be empty
- `mystery_name` must exactly match an existing mystery in the database
- The row must have the same number of fields as the header (a mismatch
  usually means an unescaped comma)
- The same `audio_filename` cannot appear on more than one row (the second
  upload would overwrite the first meditation's audio in S3)
- A filename another meditation already has is a preview warning. If that
  meditation is recorded under it, or was imported to be
  (`narration_filename`), importing overwrites its audio. If a narration
  job for it is still queued (an import that was stopped and is being run
  again, say), the new row will get **no** narration: the key is held by
  the other meditation's job, and the import refuses to fold this row into
  it, because that job would record the other meditation's words. Use
  another filename, or cancel the queued job at `/admin/jobs` first

## Error Handling

Each row finishes in one of three states:

- **OK** - the meditation was created exactly as requested
- **Warning** - the meditation was created, but something non-fatal went
  wrong: a narration could not be queued, or the meditation could not be
  attached to its set. Check these meditations afterwards

The recordings finish after the rows do, so a recording that fails is not
a row's warning: it is shown in the Narration panel and at `/admin/jobs`,
and printed by the mix and release tasks, which wait for every recording
before they exit.
- **Error** - the row failed validation and nothing was written for it

If a meditation fails validation, the error message will include:
- The mystery name that the meditation was intended for
- The specific validation errors (e.g., missing content, mystery not found)

Successfully imported meditations will not be affected by validation errors in other rows.

## Tips for Multi-Line Content

- Meditation content often contains multiple paragraphs
- To include line breaks in your CSV, enclose the entire content field in double quotes (`"`)
- Example:
  ```csv
  mystery_name,content
  The Annunciation,"Paragraph one.

  Paragraph two with a line break above."
  ```

## Audio Generation

When the `audio_filename` column is provided, the import enqueues one
recording job per configured narration voice
(`LumenViae.Curation.Jobs.NarrateMeditation`), and each job will:

1. Use the meditation content to generate audio via the ElevenLabs text-to-speech API,
   on the model and with the voice settings that voice is configured with
   (the female voice on `eleven_v3`; the male voice on `eleven_multilingual_v2`
   with style exaggeration 0.5)
2. Upload the generated audio to Amazon S3 at `voices/<voice>/<audio_filename>`
3. Record the narration against the meditation, so the API can offer that voice,
   and set the meditation's `audio_url` if this is its first recording. A
   meditation never claims audio before a recording exists

### Narration Voices

The voices live in `config/config.exs` under `:narration_voices`: a slug the
app and the S3 layout use (`female`, `male`), a display name, the ElevenLabs
voice id behind it, the model it is synthesized with, and its voice
settings (stability, similarity_boost, style). Exactly one is the default; it is the voice
the website plays and the one the API's legacy single `audio_url` field
carries, so an app build that predates voices keeps working. Every other
voice reaches the app through `narrations` on each meditation and
`GET /api/voices`.

Adding a voice is a config line plus one regeneration run:

```
mix lumen_viae.regenerate_audio --all --voice newvoice
```

Pass `--voice` to an import to record fewer voices than are configured
(`mix lumen_viae.import file.csv --voice female`), for instance to hear a set
in one voice before paying for the rest.

### Narration Pauses

Narration pauses only ever exist in the text sent to ElevenLabs; the stored
and displayed meditation content never contains pause markup.

- Every paragraph break (blank line) automatically becomes a spoken pause.
  The default duration is 1.2 seconds, set by
  `config :lumen_viae, :tts_paragraph_break_seconds` (override in production
  with the `TTS_PARAGRAPH_BREAK_SECONDS` environment variable)
- For a spot that needs a longer or shorter pause, put an inline
  `{pause:N}` marker in the CSV content, where N is seconds (decimals
  allowed, capped at 3). Example:
  `And the Word was made flesh. {pause:2.5} And dwelt among us.`
- How the seconds are spoken depends on the voice's model. Models before
  Eleven v3 (the male voice's `eleven_multilingual_v2`) take an SSML
  `<break time="Ns" />` tag and honor the duration exactly. Eleven v3 (the
  female voice) does not support break tags and offers three fixed pauses
  instead, so the seconds are bucketed: under 1s becomes
  `[short pause]` (about a second), under 2.5s becomes `[pause]` (about two
  seconds, where the paragraph default lands), and 2.5s or more becomes
  `[long pause]` (several seconds, for a deliberate reflective stop)
- A marker on its own line between two paragraphs replaces that paragraph
  break's default pause instead of adding a second pause:
  ```csv
  mystery_name,content
  The Annunciation,"Paragraph one.

  {pause:2.5}

  Paragraph two, reached after a 2.5s pause instead of the default."
  ```
- Markers are stripped before the meditation is saved; their positions are
  stored separately and used again by `mix lumen_viae.regenerate_audio`
- Malformed markers (e.g. `{pause:abc}`) and literal `<break` tags are
  rejected at validation, so run a dry run to catch them

### Regenerating Audio

To apply new pause logic, a new model, or a new voice to already-imported
meditations without re-importing, regenerate their audio in place. The S3
objects are replaced under their voice keys, the narration records are
updated, and no meditation rows are created or modified. Each recording is
a job, like an import's:

```
mix lumen_viae.regenerate_audio --set "Set Name" --dry-run
mix lumen_viae.regenerate_audio --set "Set Name"
mix lumen_viae.regenerate_audio --id 42
mix lumen_viae.regenerate_audio --all --voice female --only-missing
```

`--voice` limits the run to one voice (repeatable; every configured voice
otherwise), and `--only-missing` skips recordings that already exist, so an
interrupted run can be resumed without paying ElevenLabs twice.

A recording whose object already matches what would be recorded - the same
text, after the pause transforms, in the same voice, model and settings -
is skipped without calling ElevenLabs: every upload carries that
fingerprint in its S3 metadata. So a pause-logic, model or voice change is
recorded, a recording made before fingerprints existed is recorded once
more, and running the same regeneration twice pays for nothing the second
time. `--force` records it anyway, for a deliberate second take. A job
already waiting for the same key absorbs a forced one (one job per key
while one waits), so if a regeneration is still queued, let it finish
before forcing a second take.

`--only-missing` is for filling gaps, so it never pays to replace anything:
it skips a (meditation, voice) that has a narration row, and for one that
has none it counts any object already at the key as recorded, fingerprint
or not, and only writes the missing row. The admin
dashboard's "Meditations missing a voice" check counts what `--all
--only-missing` would fill in. A meditation whose every voice failed at
import has no `audio_url` yet; regeneration records it under the
`narration_filename` the import gave it.

Always dry-run first: it lists each recording with its pause plan and
spends no ElevenLabs credits. On the Droplet, in a shell set up as docs/PROD_ACCESS.md, "Opening the shell", says:

```
docker compose exec app /app/bin/lumen_viae eval 'LumenViae.Release.regenerate_audio(set: "Set Name")'
docker compose exec app /app/bin/lumen_viae eval 'LumenViae.Release.regenerate_audio(all: true, voices: ["female"], only_missing: true)'
```

### Updating meditations that already exist

A curated row re-cut after it shipped - a better opening, an extended
ending, a re-sourced excerpt - is edited in place rather than deleted and
re-imported, so it keeps its id, its set membership, its order and its
audio filename. The CSV names the meditation by id and carries the new
text (with the same `{pause:N}` markers), plus any of `title`, `author`
and `source`; an empty optional cell leaves that column alone:

```csv
meditation_id,title,content,source
353,Bear Them in Our Mind,"But let us not merely read of these things...","Homilies on the Gospel of St. John, Homily LXXXIV (...)"
```

```
mix lumen_viae.update priv/repo/imports/fixes.csv --dry-run
mix lumen_viae.update priv/repo/imports/fixes.csv
```

Every voice's narration is regenerated from the new words, as recording
jobs the task waits for (`--skip-audio` to leave the recordings, `--voice`
to limit them). On the Droplet, in a shell set up as docs/PROD_ACCESS.md, "Opening the shell", says, after
`docker compose cp fixes.csv app:/tmp/fixes.csv`:

```
docker compose exec app /app/bin/lumen_viae eval 'LumenViae.Release.update_csv("/tmp/fixes.csv", dry_run: true)'
```

### Set names repeat across categories

The importer looks a set up by `set_name` and `set_category` together,
because production names sets by their author and the same author has a
set in several categories ("St. Alphonsus Liguori" is four sets). A row
that names a set without its category is refused when more than one set
carries that name, rather than appended to whichever one came first.

### The voice layout, and the one-time move into it

Before voices, each meditation's `audio_url` was the whole S3 key of its
one recording - a root-level object such as `Glorious-Fulton-1.mp3`. It is
now the *filename*, and every voice's object sits at
`voices/<voice>/<filename>`. The migration that created the narrations
table recorded every existing recording as the `male` voice at its new
key; the objects are moved there (server-side copies, originals left in
place) by:

```
docker compose exec app /app/bin/lumen_viae eval 'LumenViae.Release.copy_narration_to_voice_prefix()'
```

It is idempotent - re-run it after any failure - and reports a meditation
whose original object is missing as a warning. Once the new keys have been
verified to play, the root-level originals can be deleted by hand.

### Timing a new recording

The apps light each piece of a meditation as its recording says it, and
follow the page, from the narration's `lines` (docs/JSON_API.md, "A
narration can carry its lines"). Nothing makes them at import: a recording
has none until it is timed on a Mac, and a recording made again loses
them. So after an import, or a regeneration, time what was recorded.

One rule cuts every spoken text, a meditation or a prayer, and it reads
the text alone, so every voice's recording has the same pieces
(`scripts/timed_pieces.py`): a paragraph, a line of the text or a sentence
ends a piece; a piece over 150 characters is cut at the mark nearest its
middle (a semicolon or colon, else a dash, else a comma); fewer than three
words join a neighbour. Each piece is then timed in each recording
(`scripts/piece_timings.py`): Whisper hears every word with its time, and
a piece runs from its first word to its last, its boundary the narrator's
pause where there is one.

1. For each voice, run
   `WHISPER_SMALL=<folder with small.pt> python3 scripts/retime.py meditations --voice <voice> --ids <the new ids>`.
   It downloads the live recordings through the app's signed links, times
   them and adds them to `priv/narration_lines/pieces_<voice>.json`. Free
   and local: nothing is recorded and ElevenLabs is not called. The
   scripts' heads say what they need (ffmpeg, and the Python packages
   numpy, soundfile, sherpa-onnx, torch and openai-whisper with OpenAI's
   Whisper "small" model) and what they check; a recording that fails a
   check is listed and left as it was, never guessed.
2. Add a data migration that stores the new entries, a copy of
   `priv/repo/migrations/20261221200000_time_narrations_under_one_rule.exs`
   (it updates by meditation, voice and exact S3 key, so loading the whole
   file again is safe).

The spoken Rosary's clips are timed the same way by
`scripts/retime.py clips` (docs/SPOKEN_ROSARY.md, "Lines").

To see which recordings production serves untimed, ask
`POST /api/v2/meditations/audio` for every meditation in each voice and
keep the answers whose `lines` is null.

### Requirements for Audio Generation

To enable audio generation, ensure the following environment variables are configured:

- `ELEVEN_LABS_API_KEY` - Your ElevenLabs API key (the voices and model are
  set in `config/config.exs`)
- `AWS_ACCESS_KEY_ID` - Your AWS access key
- `AWS_SECRET_ACCESS_KEY` - Your AWS secret key
- `AWS_S3_BUCKET` - Your S3 bucket name (defaults to lumenviae-audio)
- `AWS_REGION` - AWS region (defaults to us-east-2)

### Audio Processing During Import

- The import writes the rows first, then enqueues one job per meditation
  and voice on the `elevenlabs` queue; success messages say "(narration
  queued: female, male)". A dry run enqueues nothing
- The jobs survive restarts and deploys. `mix lumen_viae.import` runs them
  on its own node and waits for the last one, printing each recording;
  `LumenViae.Release.import_csv/2` enqueues on production's queue, where the
  web app records them, and waits unless given `wait: false`; the admin
  screen follows them live
- Synthesis takes roughly 10-60 seconds per meditation; the client waits up
  to 2 minutes per attempt before treating the request as timed out

> **Before recording from a laptop, stop every other dev server on the
> same database, or give the task its own.** Every worktree shares
> `lumen_viae_dev`, and any `./dev.sh` running this branch's code runs the
> `elevenlabs` queue too, so it can pick up the task's jobs and record them
> with its own code and its own `.env`. A server on a branch without these
> workers runs no `elevenlabs` queue and leaves them alone, but a server on
> an older revision of this one would not. Either stop the other servers,
> or run the task against a copy:
> `createdb -h localhost -U postgres -T lumen_viae_dev <name>` and
> `DEV_DATABASE=<name> mix lumen_viae.<task> ...`.

- **A clip is paid for once.** A failure that produced no audio (a refused
  connection, a 429 rate limit, an ElevenLabs 5xx, an S3 check that could
  not be made) is retried by the job, up to five attempts, waiting 30
  seconds and doubling. A failure ElevenLabs may already have charged for
  (a timeout, a dropped connection, audio that came back but could not be
  uploaded) is not retried: the job is cancelled with the reason, and a
  second run records it if it really is missing. Permanent failures (bad
  API key, rejected request) cancel at once. A retry or a duplicate job
  finds its own upload, or a matching one, in S3 and spends nothing
- If a voice's recording fails, the meditation is still there without it;
  when every voice fails it has no `audio_url`, but it keeps the filename
  it was imported with (`narration_filename`), so the repair below can
  still record it
- A failed voice is filled in later with
  `mix lumen_viae.regenerate_audio --all --only-missing`; nothing needs
  re-importing

## Notes

- The CSV file must use comma (`,`) as the delimiter
- Text fields with commas or line breaks should be enclosed in double quotes
- To include a quote character within quoted text, double it: `"He said ""Hello"""`
- The first row must be the header row with column names
- Only one CSV file can be uploaded at a time
- You can import multiple meditations for the same mystery (e.g., different authors or perspectives)
