---
description: Import a meditations CSV with mandatory dry-run first (local or prod)
---

Import a meditations CSV file into LumenViae. Arguments: $ARGUMENTS

The first argument is the CSV path (default: the most recently modified CSV
in priv/repo/imports/). If the arguments include the word "prod", run the
production workflow; otherwise run locally.

CSV content must follow docs/MEDITATION_CURATION_GUIDE.md (verbatim text,
standalone context, paragraph breaks). If a CSV clearly violates it, flag
this to the user before importing.

## Rules (non-negotiable)

1. ALWAYS dry-run before any real import. Never skip this.
2. If the dry run reports any errors, STOP. Report the errors and do not run
   the real import.
3. Before a real import, confirm with the user exactly what will be created
   (rows, set name, audio filenames) and that audio generation will spend
   ElevenLabs credits and upload to the production S3 bucket.
4. Never print secret values. Check presence only (e.g. `env | grep -c KEY`).

## Local workflow

1. `mix compile` - stop on any compilation error.
2. `mix lumen_viae.import <csv> --dry-run` - review output with the user.
3. On explicit user confirmation: `mix lumen_viae.import <csv>`.
4. Report results and remind the user to verify at localhost /admin.

Local runs write to the dev database, but real runs still generate real
audio and upload to the shared S3 bucket. Offer `--skip-audio` if the user
only wants to test database writes.

## Prod workflow

Production is the DigitalOcean Droplet (docs/PROD_ACCESS.md). These steps
need the owner's own login there; a session has only the read-only
`droplet-ro`, so give them to the owner to run, in `/srv/lumenviae`.

1. Confirm the new import code is deployed (`droplet-ro status` shows the
   release's commit); ask before deploying.
2. Check that ELEVEN_LABS_API_KEY and the storage keys are set in the app,
   by name only: `docker compose exec app printenv | cut -d= -f1 | sort`.
3. Copy the CSV over, then into the app's container:
   `scp <csv> abraham@<the Droplet's address>:/tmp/`, then
   `docker compose cp /tmp/<basename>.csv app:/tmp/<basename>.csv`.
4. Dry run:
   `docker compose exec app /app/bin/lumen_viae eval 'LumenViae.Release.import_csv("/tmp/<basename>.csv", dry_run: true)'`
5. Review dry-run output with the user. On explicit confirmation, run the
   same command without `dry_run: true`.
6. Remind the user to verify at www.lumenviae.org/admin.

A deploy replaces the app's container, and `/tmp` in it goes too: copy the
file again if one lands between the steps.

Known limitation: audio generation fails under `bin/lumen_viae eval`
because the HTTP client applications (req, ex_aws, hackney) are not
started in that environment - the first audio row crashes the import
after earlier rows were already written. Until LumenViae.Release starts
those apps, run audio-generating imports through the admin UI at
/admin/meditations/import; `dry_run: true` and `skip_audio: true` are
safe under eval.

For general prod inspection and edits outside imports, see
docs/PROD_ACCESS.md - the default is a remote IEx shell
(`/app/bin/lumen_viae remote`) using the app's context modules.
