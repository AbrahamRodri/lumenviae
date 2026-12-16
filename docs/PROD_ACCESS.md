# Production Access

How to inspect and edit production data. Since November 2026 production is
one DigitalOcean Droplet, `lumenviae-prod-2`, running the Docker Compose
stack `lumenviae` (services `app`, `db`, `office`, `caddy`) from
`/srv/lumenviae` (deploy/vm). Fly keeps only the `lumenviae` app as a proxy
that forwards `lumenviae.fly.dev` for installed apps (deploy/fly-proxy); the
Fly database was destroyed on 23 Nov 2026.

The standing default for both reports and edits is a **remote IEx shell
against the running release**, using the app's own domain module. There is
no separate database user and no direct `psql` access by default.

Rationale: `LumenViae.Rosary` already exposes the reads reports need, and writes go
through the resources' actions, so app invariants (label vocabulary,
category inclusion, meditation set ordering) are enforced and every change
leaves a version row. Raw
SQL bypasses all of it - an `UPDATE` on `meditation_set_meditations` can
silently corrupt set ordering in a way nothing notices until someone prays
that set.

## Prerequisite

A shell on the Droplet as its owner, `abraham` (key login only; the user is
set up in `deploy/vm/cloud-init.yaml`). CI deploys as `deploy`, which can
run Docker and nothing else. Agent seats have neither: they read logs and
status through the read-only `droplet-ro`, and the site's health through
`/healthz`.

```
ssh abraham@<the Droplet's address>
cd /srv/lumenviae
```

The stack always runs; `docker compose ps` shows it.

## Hosting cost

Since the hosting move (November 2026):

| Where | What runs | About USD a month |
|---|---|---|
| DigitalOcean Droplet `lumenviae-prod-2` | the app, Postgres 17, the Office engine and Caddy (deploy/vm) | 6 |
| Fly app `lumenviae` | the proxy for installed apps (deploy/fly-proxy) | see Fly's bill |
| Fly app `lumenviae-db` | destroyed 23 Nov 2026 (final dump in R2, `site-backups/fly-final/`) | 0 |
| Fly app `lumenviae-office` | stopped since the move, not destroyed | under 1 |
| Cloudflare R2 | artwork, chants, narration and the nightly backups | see Cloudflare's bill |

The Fly organisation also holds `carlosassist` and `weddpix`, which are not
Lumen Viae: stopped, with a 1GB volume each (about 0.60 a month together).

**One machine.** Everything runs on the one Droplet. A deploy replaces the
app container (`docker compose up -d --wait`, deploy/vm/compose.yml), and a
crash or a host failure is downtime until Docker or the Droplet restarts it
(docs/DEPLOY_WATCH.md has the recovery).

## Opening the shell

On the Droplet, in `/srv/lumenviae`. Compose asks for `IMAGE` even to run
a command in a container that is already up, so give it any value first;
the same goes for every `docker compose exec` below:

```
export IMAGE=unused-by-exec
docker compose exec app /app/bin/lumen_viae remote
```

This attaches to the running node. `Ctrl+C Ctrl+C` detaches. Detaching does
not stop the app, but do not run `System.halt/0` - that kills the node.

For a single command without an interactive session, use `rpc`, which runs
the expression on the running node with the application (and the Repo)
already started:

```
docker compose exec app /app/bin/lumen_viae rpc 'IO.inspect(LumenViae.Rosary.count_meditations())'
```

`eval` is different: it boots a separate node WITHOUT starting the
application, so domain functions crash there with "could not lookup Ecto
repo LumenViae.Repo because it was not started". Use `eval` only for the
`LumenViae.Release.*` tasks, which start the repo themselves via
`Ecto.Migrator.with_repo`. For everything else: `rpc` for one-off reads,
`remote` for exploration.

/tmp and shell state belong to the container: a deploy replaces it.

## Reports (read-only)

Use the domain functions rather than writing queries where one exists:

```elixir
alias LumenViae.Rosary

Rosary.count_mysteries()
Rosary.count_meditations()
Rosary.count_meditation_sets()
Rosary.count_archived_meditations()
length(Rosary.public_meditation_ids_missing_audio())
Rosary.count_meditations_not_in_any_set()

# Per-set meditation counts, keyed by set id
Rosary.meditation_set_stats()

# Completions
Rosary.count_total_completions()
Rosary.count_completions_today()
Rosary.count_completions_last_days(30)
Rosary.get_completions_by_set()
Rosary.get_recent_completions(10)
```

Set completeness, for finding sets with the wrong number of meditations:

```elixir
stats = Rosary.meditation_set_stats()
count = fn set -> get_in(stats, [set.id, :meditation_count]) || 0 end

Rosary.list_meditation_sets!()
|> Enum.reject(&(count.(&1) == Rosary.expected_meditation_count(&1.category)))
|> Enum.map(&{&1.name, &1.category, count.(&1)})
```

Meditation counts per category, composed from domain functions rather than
a query:

```elixir
counts = Rosary.meditation_counts_by_mystery()

Rosary.list_mysteries!()
|> Enum.group_by(& &1.category)
|> Map.new(fn {category, mysteries} ->
  {category, mysteries |> Enum.map(&Map.get(counts, &1.id, 0)) |> Enum.sum()}
end)
```

If no domain function fits, add a read action and a `define` rather than
writing a query in the shell. `LumenViae.Rosary` is the only way into the domain (see
docs/ARCHITECTURE.md), and a one-off `Repo.all` here is both unreviewed and
unrepeatable.

## Jobs

The console's `/admin/system` shows the queues, recent failures and the
crontab, and Oban Web at `/admin/jobs` every job. From a shell, the same
through `LumenViae.Release`, with `rpc` so they run inside the app (on the
Droplet, in `/srv/lumenviae`):

```
docker compose exec app /app/bin/lumen_viae rpc 'LumenViae.Release.jobs_summary()'
docker compose exec app /app/bin/lumen_viae rpc 'LumenViae.Release.job_failures(20)'
docker compose exec app /app/bin/lumen_viae rpc 'LumenViae.Release.retry_jobs(queue: "geolocation")'
docker compose exec app /app/bin/lumen_viae rpc 'LumenViae.Release.cancel_job(42)'
docker compose exec app /app/bin/lumen_viae rpc 'LumenViae.Release.run_scheduled_job("LumenViae.Office.Jobs.WarmCache")'
```

`retry_jobs/1` takes one of `id:`, `queue:` or `worker:`. Read
`job_failures/1` before retrying the `elevenlabs` queue: a recording
cancelled as "may be billed" needs its S3 key checked by a person first
(docs/ARCHITECTURE.md, "Paying ElevenLabs once").

`GET https://www.lumenviae.org/healthz` answers `{"status", "version", "commit", "db"}`,
200 or 503, for an uptime monitor.

## Edits

Prefer the admin UI at https://www.lumenviae.org/admin for routine content
work. It exists for this and goes through the same validations.

Use the shell only when the admin UI cannot express the change. When you do:

1. Confirm last night's backup reached R2 (the Server panel of
   `/admin/system`, or the timer's log), and take a fresh one before
   anything large:

   ```
   journalctl -u backup@lumenviae -n 5
   sudo systemctl start backup@lumenviae.service
   ```
2. Read the current value first, so the change can be reversed by hand.
3. Go through `LumenViae.Rosary`, never `Repo.update_all/2` or raw SQL. The
   domain functions run the same validations the admin UI does, and leave
   the same version row.

```elixir
set = Rosary.get_meditation_set!(42)
set.description

Rosary.update_meditation_set(set, %{description: "..."})
```

Rules for anyone (including Claude) operating this shell:

- Never run destructive statements without explicit, specific confirmation
  of the exact statement. A general "go ahead" does not cover deletes.
- Never `Repo.delete_all/1` or `TRUNCATE`.
- Do not print secrets. Check presence only, e.g. `System.get_env("X") != nil`.

## Changing a setting

The app's settings are environment variables in `/srv/lumenviae/.env` on
the Droplet (mode 600; the names are in `deploy/vm/env.example`). Edit the
file there, then restart the app on the image it already runs:

```
export IMAGE=$(docker inspect -f '{{.Config.Image}}' lumenviae-app-1)
export RELEASE_COMMIT=${IMAGE##*:}
docker compose up -d --wait app
```

## Console admins

Nobody can sign up to the console, and production has no mailer. Once one
admin exists, the console's Admins screen (`/admin/admins`) adds admins,
replaces another admin's password and changes your own, each asking for
your own password again; a generated password is shown once there. The
first admin, and a password nobody signed in can reset, come from this
shell. Both commands print a generated password once; nothing stores it in
the clear, so copy it before closing the terminal.

```
docker compose exec app /app/bin/lumen_viae eval 'LumenViae.Release.create_admin("you@example.com")'
docker compose exec app /app/bin/lumen_viae rpc 'LumenViae.Release.reset_admin_password("you@example.com")'
```

A reset signs that admin out everywhere: it revokes every token they hold
and, because it runs with `rpc` inside the running app, closes the console
tabs they already have open, on every machine. Under `eval` the tokens are
still revoked, but open tabs keep working until they next load a page, so
use `rpc`. Both run with `authorize?: false`,
because before the first admin exists there is nobody to act as, and
whoever holds this shell already holds the database. The session tokens
are signed with `TOKEN_SIGNING_SECRET` if it is set (an empty value counts
as unset; one shorter than 32 bytes stops the app booting), and otherwise
with a key derived from `SECRET_KEY_BASE`, so rotating `SECRET_KEY_BASE`
signs every admin out. A session lasts 7 days, then asks you to sign in
again, a console tab left open included: it is sent to the login page when
its token expires. Expired and revoked tokens are deleted from
`admin_tokens` every twelve hours.

`ADMIN_PASSWORD` is no longer read, but keep it until rolling back to a
release from before admin accounts is off the table. Those releases sign
in with it, and fall back to the password `changeme` when it is missing.
When you are sure, take its line out of `.env` ("Changing a setting").

If you ever roll back after that, set a strong `ADMIN_PASSWORD` first
(docs/ASH_MIGRATION.md, "Admin accounts and policies").

## Seeding and imports

Seeding is idempotent (matched on category + order, existing rows skipped):

```
docker compose exec app /app/bin/seed
```

Note: `rel/overlays/bin/seed` sets `RESET_DB=true FORCE_SEED=true`. Neither
variable is read anywhere in the codebase today, so the script is safe, but
do not wire those names up to destructive behavior without renaming them
first.

CSV imports have their own workflow, including the mandatory dry run - see
[CSV_IMPORT_GUIDE.md](CSV_IMPORT_GUIDE.md) and the `/import-meditations`
command.

## If you need psql anyway

For heavy analytical queries where IEx is awkward, use a read-only role
rather than the app's credentials. On the Droplet the database is the
Compose service `db`, reachable only inside the stack; from
`/srv/lumenviae`:

```
docker compose exec db psql -U lumen_viae lumen_viae
```

First confirm the actual database and app-role names rather than assuming
them (the Droplet's are `lumen_viae`; Fly's old database was `lumenviae`):

```sql
\l
SELECT current_database(), current_user;
```

Then, substituting the confirmed names:

```sql
CREATE ROLE claude_ro LOGIN PASSWORD '...';
GRANT CONNECT ON DATABASE <database> TO claude_ro;
GRANT USAGE ON SCHEMA public TO claude_ro;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO claude_ro;
ALTER DEFAULT PRIVILEGES FOR ROLE <app-role> IN SCHEMA public
  GRANT SELECT ON TABLES TO claude_ro;
```

The `FOR ROLE <app-role>` clause matters: without it, the default applies
only to tables created by the admin role running the statement. Tables
created by future migrations run as the app's DATABASE_URL role, so
omitting the clause leaves every new table unreadable by claude_ro.

Do NOT put the connection string in `.env`: dev.sh exports every line of
that file into each local dev server's environment, which would hand prod
credentials to the dev app. Keep it in a separate gitignored file such as
`.env.prod-ro` and source it only in the shell session doing the reporting:

```
source .env.prod-ro && psql "$DATABASE_RO_URL" -c '...'
```

## AWS: accounts, profiles, and who may do what

Everything Lumen Viae uses lives in AWS account **536691528861**, region
**us-east-2**. There is a second account (603052864662) created through the
"new AWS experience" signup; it holds nothing and is not used.

### Buckets

| Bucket | Visibility | Holds |
| --- | --- | --- |
| `lumenviae-audio` | private; served as presigned URLs | ElevenLabs narration. The unlicensed consecration chants still sit under `prayers/` but were withdrawn and are no longer signed (`GET /api/prayers/:id/audio` answers 410) |
| `lumenviae-images` | objects publicly readable; listing and writing denied | the paintings: meditation sets' and authors', the mysteries', and the Seven Sorrows' card's |

They are deliberately separate buckets rather than one bucket with a public
prefix. Artwork has to be served from a stable unsigned URL the iOS app can
cache for offline prayer, while narration is paid content that must stay
private - and a mistake in one bucket's policy cannot then expose the other.

On `lumenviae-images`, public ACLs are blocked and only the bucket policy
grants access, so there is exactly one place to audit. That policy allows
`s3:GetObject` and nothing else: the bucket is world-readable, never
world-writable or enumerable.

### Identities

Two IAM users, each scoped to only those two buckets. Neither can create or
delete a bucket, change a bucket policy, alter a public-access-block, or set
an ACL - those are explicit `Deny` statements, which beat any `Allow` that a
future policy might add.

| User | Used by | May | May not |
| --- | --- | --- | --- |
| `lumenviae-s3-access` | the Phoenix app (`.env`, here and on the Droplet) | `GetObject`, `PutObject` | delete anything, list buckets |
| `lumenviae-agent` | local CLI and agent work | list the two buckets, `GetObject`, `PutObject`, `DeleteObject` | anything else |

The app cannot delete, because it never needs to: a re-import overwrites an
object by writing the same key. Deletion belongs to a human at a terminal,
which is why only `lumenviae-agent` has it.

`lumenviae-s3-access` carried the AWS-managed `AmazonS3FullAccess` until
19 August 2026. That granted every S3 action on every bucket in the account
to a key that sits in a dotfile and, then, in Fly secrets; it was replaced with the
inline `LumenViaeAppBucketsOnly` policy above.

### Local profiles

```
aws sts get-caller-identity --profile lumenviae-agent   # scoped, use this
aws sts get-caller-identity --profile lumenviae-prod    # account root, rare admin only
```

`lumenviae-prod` is a browser-login session as the account **root** user. It
expires after 12 hours and is renewable for 90 days with:

```
aws login --region us-east-2 --profile lumenviae-prod
```

Use it only for things the scoped user is deliberately denied - creating a
bucket, changing a policy, managing IAM. Everything else goes through
`lumenviae-agent`.
