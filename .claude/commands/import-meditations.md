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

Production is the DigitalOcean Droplet (docs/PROD_ACCESS.md). Only
Abraham has a shell there (`ssh abraham@<the Droplet>`, then
`cd /srv/lumenviae`, then the two `export` lines in docs/PROD_ACCESS.md,
"Opening the shell"), so steps 2 to 4 are his, or run with him watching.

1. Confirm the new import code is deployed: `curl -s
   https://www.lumenviae.org/healthz` names the commit. If it is behind,
   merge and deploy first (docs/CI.md; ask before deploying).
2. `grep -oE '^(ELEVEN_LABS_API_KEY|AWS_ACCESS_KEY_ID|AWS_SECRET_ACCESS_KEY)=' .env`
   - verify the three names exist (names only, never the values).
3. Copy the CSV to the Droplet (`scp <csv> abraham@<the Droplet>:/tmp/`),
   then into the app container:
   `docker compose cp /tmp/<basename>.csv app:/tmp/<basename>.csv`.
4. Dry run:
   `docker compose exec app /app/bin/lumen_viae eval 'LumenViae.Release.import_csv("/tmp/<basename>.csv", dry_run: true)'`
5. Review dry-run output with the user. On explicit confirmation, run the
   same command without `dry_run: true`.
6. Remind the user to verify at www.lumenviae.org/admin.

There is one app container, so steps 3 to 5 all reach the same `/tmp`. A
deploy replaces the container and empties it: copy the CSV again after one.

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
