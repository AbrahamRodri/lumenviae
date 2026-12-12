# Watching a deploy

Production is deployed by hand: "Run workflow" on `main` in the Actions tab,
or `gh workflow run ci.yml --ref main` (docs/CI.md). A merge alone deploys
nothing, so several merges can go out in one deploy. Work ships in batches, and each batch is watched until it is known not to be broken
before the next one starts.

## What production must do

What the iPhone and Android apps depend on, and how `bin/prod-feature-check`
proves each one, the way the apps call it:

| Feature | Checked by |
| --- | --- |
| Up, database answering, serving the commit just merged | `/healthz` |
| Today's mysteries, the schedule, the mysteries and categories, the streak milestones | `/api/v2/rosary-content` with those sections |
| Meditation sets by category (iPhone) | `/api/meditation-sets?category=` for the four categories |
| A set's meditations, with a signed audio link that opens | `/api/meditation-sets/:id`, then a one-byte GET of the first link, which must be a presigned R2 link (`*.r2.cloudflarestorage.com`) |
| Refreshing one meditation's audio link (iPhone) | `/api/meditations/:id/audio`, and the link opens from R2 |
| A set's meditations and narrations (Android) | `/api/v2/meditation-sets/:id?include=...`, and a narration opens from R2 |
| Artwork | a set's `image_url` is on `media.lumenviae.org` (the R2 bucket's public name) and opens as an image |
| Narration voices | `/api/v2/voices` (a default voice) and `/api/voices` |
| The spoken Rosary | `/api/v2/rosary-audio?voice=`, and a clip opens from R2 |
| The Prayer Book with its orders of prayer | `/api/v2/prayer-book`: 100+ prayers, 11 orders, 4 songs to Mary, every order's prayers present |
| The Chant Library | `/api/v2/chant-library`, a recording opens (from whichever host serves the chants, printed: S3 until the chants are switched to R2), and the sung sets name only chants it holds |
| The Consecration, True Devotion, St. Carlo Acutis, the Marian Library, Spiritual Reading | each document with its sections non-empty (34 Consecration days; every book has a Gutenberg number and a chapter pattern) |
| The Divine Office | today's day and Lauds in v2, and v1 `/api/office/<today>` |
| The admin console | `/admin/login` answers with a password field |
| The website | `/` answers |
| Recording a finished Rosary | `POST /api/v2/completions/check`: the write's own checks on a visible set, answered `201` with nothing recorded |

It only reads: GETs, and a one-byte ranged GET of one audio file, one
image and one chant to prove the links open. It never writes, records or
generates anything, ElevenLabs included. Each feature prints `ok` or
`FAIL <why>` on one line, and any failure exits non-zero.

```
bin/prod-feature-check                    # about ten seconds
EXPECT_COMMIT=<sha> bin/prod-feature-check  # and /healthz must serve <sha>
```

`ARTWORK_HOST` and `AUDIO_HOST_SUFFIX` change the hosts it expects, for a
move of the files to another store; in the hourly run they are repository
variables of the same names (unset means the R2 defaults), so a rollback to
S3 sets them instead of editing the script.

When a batch adds something the apps depend on, add it to the table and to
the script in the same batch.

## Before merging

Merge `origin/main` into the batch branch, then mark the PR ready for
review, which runs CI on it (docs/CI.md). Wait for that run to finish, with
its jobs actually run, before merging: while the PR was a draft its checks
were skipped, and a skipped check counts as passing. The run tests the
branch as it is, and branch protection does not ask for it to be up to
date with `main`, so merge `main` in first.

## Right after the deploy

The deploy job's last two steps check production with the merged commit
expected on `/healthz`: `bin/post-deploy-check` (up and the launch calls,
retrying for about a minute while the new machine settles), then
`bin/prod-feature-check` (every feature above). A failure marks the run
red. It never rolls anything back.

## The status endpoint

`GET /ops/status` is a deeper look for an agent or a person: the release
and commit, the database, whether S3 signs a link and reaches the audio
bucket, the Office engine, geolocation, whether an ElevenLabs key is set
(never called), every job queue's counts by state and the ten most recent
failed jobs (worker, queue, state, the first line of the error). It names
no key, URL or argument.

It answers only `authorization: Bearer <OPS_STATUS_TOKEN>`; without the
variable set, or with a wrong token, it is a 404. Seats cannot set Fly
secrets, so Abraham sets it once, and the same value for the scheduled
check. `fly secrets set` restarts the app on a new release, so run it when
a restart is fine (or add `--stage`, and the next deploy picks it up).
The `gh` half runs as the personal account, since the active one cannot
reach this repo:

```
TOKEN=$(openssl rand -hex 32); fly secrets set OPS_STATUS_TOKEN=$TOKEN --app lumenviae && GH_TOKEN="$(gh auth token --user AbrahamRodri)" gh secret set OPS_STATUS_TOKEN --repo AbrahamRodri/lumenviae --body "$TOKEN"
```

`bin/prod-feature-check` reads it when `OPS_STATUS_TOKEN` is in its
environment and fails on any check in `error`; without it, it says it
skipped it.

## Every hour, unattended

`.github/workflows/prod-check.yml` runs `bin/prod-feature-check` at 17
minutes past every hour, and can be started by hand. A failure fails the
run, and GitHub emails the repository's owner. It reads production only.
Each run then pings the healthchecks.io check "lumenviae prod"
(`HC_PROD_PING_URL`): its plain URL on success, `/fail` with the output on
a failure. Hourly is free: the repository is public, and GitHub-hosted
runners are unmetered for public repositories (a run takes about 15
seconds).

GitHub's schedule alone is not enough. It delays scheduled runs at busy
times and skips many outright: from 23 November to 11 December 2026 the
hourly schedule started a run only about every 10 hours (4 to 27 hours
apart), every run succeeded, and every gap was a "lumenviae prod" down
email while the site was answering. It also pauses a public repository's
schedules after 60 days with no commits. So the Droplet starts the
workflow by hand every hour, at 47 minutes past
(`deploy/vm/bin/prod-check-dispatch`, `systemd/prod-check-dispatch@.timer`);
a run started that way starts at once, and still runs on GitHub's runners,
from outside the server. The schedule at :17 stays as a fallback. If the
Droplet is down, nothing starts the check and its missing pings say so,
beside "lumenviae system".

### Installing the hourly start

Once, as Abraham's own user on the Droplet, after the deploy that brings
`bin/prod-check-dispatch` and its units. First, in GitHub (Settings,
Developer settings, Fine-grained tokens), a token for this repository only
with the permission "Actions: Read and write" and nothing else; it goes in
1Password beside the other server secrets.

```
sudo -u deploy install -m 600 /dev/null /srv/lumenviae/prod-check-dispatch.env
sudoedit -u deploy /srv/lumenviae/prod-check-dispatch.env   # GH_DISPATCH_TOKEN=<the token>
sudo sh -c 'cp /srv/lumenviae/systemd/prod-check-dispatch@.* /etc/systemd/system/'
sudo systemctl daemon-reload
sudo systemctl enable --now prod-check-dispatch@lumenviae.timer
sudo systemctl start prod-check-dispatch@lumenviae.service
journalctl -u prod-check-dispatch@lumenviae -n 5    # ends "prod-check-dispatch: started the production check on ..."
```

The Actions tab then shows a run started by hand. Once a few hours of runs
have come in on the hour, set the "lumenviae prod" check's grace back to 1
hour on healthchecks.io (the table below), so a real failure emails within
two hours.

## The watch: 15 to 30 minutes

Read-only, with the agent token (`fly-ro`, or the `lumenviae-prod-logs`
skill). No step here changes production.

1. `fly-ro status --app lumenviae`: one machine, started, on the new
   release; the release number went up by one.
2. `fly-ro logs --app lumenviae --no-tail`, then again every few minutes.
   Each request is one line, `request method= path= status= duration_ms=`,
   and every failure is an `[error]` line:
   - `fly-ro logs --app lumenviae --no-tail | grep '\[error\]'`: nothing
     new. The kinds: `request ... status=5xx`, `request_failed` (a request
     that raised, with its exception), `job_failed` (a job attempt, with its
     worker, attempt and error), and crash reports (`** (`,
     `GenServer ... terminating`).
   - `... | grep 'status=5'`: no run of 5xx.
   - `... | grep -E 'duration_ms=[0-9]{4,}'`: no request taking a second or
     more, beyond the Office's first fetch of a day.
   - no `DBConnection` errors: the database is one small machine, and an
     out-of-memory restart looks like a wave of these (docs/PROD_ACCESS.md).
3. `bin/prod-feature-check` once more at the end (with the token, if you
   have it).
4. For a batch that changed something the apps read, open it on a phone:
   the screens the batch touched load.

Fifteen quiet minutes is enough for a docs or content batch; give a batch
with a migration, a dependency upgrade or new routes the full thirty.

Fly's own metrics (requests, response times, memory) are on the app's
Metrics tab in the Fly dashboard, free, through Abraham's login; the agent
token cannot read them.

## When it is broken

Fix forward when the cause is clear and small: the fix goes through the
same PR, CI and deploy as anything else. Otherwise roll back at once.

**Roll back by reverting the merge on `main`.** The revert is the new tip,
and the next deploy run ships it like any other commit (docs/CI.md, "The deploy only ever
moves forward").

1. Find the last good merge: `git log --first-parent --oneline origin/main`;
   the one before the batch's merge commit.
2. Revert the batch's merge commit on a branch and open a PR:
   `git revert -m 1 <merge sha>`.
3. Run CI on the branch, merge it, run the deploy, and watch it too.

A revert does not undo a migration. If the batch migrated the database,
check the revert still runs against the new schema before merging it; if it
does not, fix forward instead.

**An image rollback is Abraham's, never a seat's** (seats have no Fly write
access). To put the previous release back without waiting for CI, he would
run, from his own login:

```
fly releases --app lumenviae --image   # the last good release's image
fly deploy --app lumenviae --image <that image>
```

`main` then still holds the broken commit, so revert it on `main` as well,
or the next deploy brings it back.

## Watch and rollback

Production is the Droplet (docs/HOSTING_RECIPE.md). Four checks watch it,
all on healthchecks.io's free plan, in Abraham's account, beside each
other on one dashboard. Each emails when a ping says `/fail` or when an
expected ping does not arrive in time, so a check that stops running is
noticed as surely as one that fails.

| Check | Pinged by | Period, grace (to set) | What it catches |
| --- | --- | --- | --- |
| lumenviae backup | `deploy/vm/bin/backup`, nightly at about 03:30 UTC (`BACKUP_PING_URL`) | 1 day, 2 hours | the night's `pg_dump` did not reach R2 whole: the database, R2, the token or the timer |
| lumenviae restore test | `deploy/vm/bin/restore-test`, Sundays at about 04:30 UTC (`RESTORE_TEST_PING_URL`) | 7 days, 6 hours | the newest dump does not restore, or restores with another schema than the live one |
| lumenviae prod | `.github/workflows/prod-check.yml`, started hourly by `deploy/vm/bin/prod-check-dispatch` on the Droplet, GitHub's schedule as a fallback (`HC_PROD_PING_URL`) | 1 hour, 1 hour | a feature the apps use fails from outside, as the apps call it: the site, the API, the Office, the R2 files |
| lumenviae system | `deploy/vm/bin/system-check`, every 15 minutes (`HC_SYSTEM_PING_URL`) | 15 minutes, 15 minutes | the server itself: disk on `/` at 80% or more, memory and swap under 10% free, a container of app, db, office or caddy not running, `/healthz` not answering on the machine; and, by its missing pings, the server down |

Each deploy to the VM ends by removing old release images, keeping the
running one and the two newest others for a rollback, and the build cache
(`deploy/vm/bin/prune-images`, after the checks pass; a failed prune never
fails the deploy). On 5 November 2026 those filled the disk to 99% and a
deploy failed. `bin/prune-images --dry-run` on the server lists what it
would remove.

The system check's email says what is wrong (the `/fail` ping carries the
reasons). The prod check's carries the failing run's output; the run itself
is in the Actions tab.

### Restoring production on a new Droplet

When the Droplet is lost or broken past repair. The data is the newest R2
dump (nightly, kept 30 days); everything else comes from this repository.

1. **A Droplet**, as in docs/HOSTING_RECIPE.md, "Setting up a server",
   steps 2 and 3: the same firewall, Basic 1 GB in SFO3, Ubuntu 24.04,
   `deploy/vm/cloud-init.yaml` as user data. If DigitalOcean's weekly
   Droplet backup is newer than the trouble, create the Droplet from that
   backup instead: it already holds `.env`, `backup.env`,
   `system-check.env`, `prod-check-dispatch.env` and Caddy's certificates,
   so skip to step 5.
2. **The secrets**, as `deploy` in `/srv/lumenviae`: `.env` (names in
   `env.example`), `backup.env`, `system-check.env` and
   `prod-check-dispatch.env`, each mode 600,
   from 1Password.
3. **CI's address:** the repository secrets `VM_HOST` and
   `VM_SSH_KNOWN_HOSTS` (`ssh-keyscan <new ip>`), then re-run main's
   newest CI run: its deploy copies `deploy/vm/`, starts the stack and
   migrates an empty database.
4. **The data:** stop the app, restore the newest dump into the live
   database the way `bin/restore-test` restores into its scratch one, with
   `pg_restore --clean --if-exists --no-owner`, and start the app
   (docs/HOSTING_RECIPE.md, "Restoring for real").
5. **DNS:** in Cloudflare, `@` and `www` to the new addresses (TTL 60).
   Caddy gets its certificates by DNS-01 before the switch, so HTTPS works
   at once.
6. **The timers** (docs/HOSTING_RECIPE.md, "Setting up a server",
   step 5, "Installing the system check" below and "Installing the hourly start" above), then `bin/prod-feature-check` from anywhere.

About 45 minutes to an hour, most of it the Droplet's first boot
(cloud-init: about 10 minutes), gathering the secrets, and the deploy
(about 5 minutes). The restore itself is the weekly restore test's work:
`journalctl -u restore-test@lumenviae` shows its start and end, which is
the time step 4 takes. Writes since the night's dump (a day's Rosary
completions at most) are lost unless the old disk can still be read.

### Back to Fly

While Fly still has its machines and its database, Fly is the fallback:
docs/CUTOVER_DIGITALOCEAN.md, "Rollback to Fly", in short, and
`reports/rig/hosting-move-scripts/ROLLBACK-FLY.md` in the workspace as the
whole procedure (about 45 to 75 minutes): bring the machines back from the
saved scale-down commands, keep Fly's data (`fly-final.sh`, which stores
the final dump in R2 `site-backups/fly-final/`), copy the Droplet's
database into Fly, unset `HOSTING` so CI deploys to Fly again, then DNS.
Installed iPhones on 4.1 and earlier call `lumenviae.fly.dev` directly, so
their completions land on Fly whichever way DNS points.

A rollback that moves the files off R2 (Fly reads AWS S3, or
`switch-r2.sh rollback` on the Droplet) changes the hosts the production
check expects. Set the repository variables before the next check runs, or
it fails on hosts that are right:

```
GH_TOKEN="$(gh auth token --user AbrahamRodri)" gh variable set ARTWORK_HOST -R AbrahamRodri/lumenviae --body <the S3 bucket's host>
GH_TOKEN="$(gh auth token --user AbrahamRodri)" gh variable set AUDIO_HOST_SUFFIX -R AbrahamRodri/lumenviae --body .amazonaws.com
```

`/api/meditation-sets` shows the artwork host in each `image_url`. Delete
both variables when the files are back on R2.

### Installing the system check

Once, as Abraham's own user on the Droplet, after the deploy that brings
`bin/system-check` and its units (each deploy copies `deploy/vm/bin` and
`deploy/vm/systemd` to `/srv/lumenviae`):

```
sudo -u deploy install -m 600 /dev/null /srv/lumenviae/system-check.env
sudoedit -u deploy /srv/lumenviae/system-check.env   # HC_SYSTEM_PING_URL=<the check's URL>
sudo sh -c 'cp /srv/lumenviae/systemd/system-check@.* /etc/systemd/system/'
sudo systemctl daemon-reload
sudo systemctl enable --now system-check@lumenviae.timer
sudo systemctl start system-check@lumenviae.service
journalctl -u system-check@lumenviae -n 5    # ends "system-check: ok (...)"
```
