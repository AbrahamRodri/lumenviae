#!/bin/bash
# Refresh the local development database from a production snapshot.
#
# One way, always. Production is read with pg_dump and is never written to;
# the only thing this script writes is the local database. Local edits are
# expected to be discarded by the next run - that is the point of having it.
# Run it whenever the local catalog has drifted from what is live.
#
#   ./sync_prod_db.sh          refresh, asking before dropping the local DB
#   ./sync_prod_db.sh -y       refresh without asking
#   ./sync_prod_db.sh --dump-only   take a snapshot, restore nothing
#
# Production is the Droplet (docs/PROD_ACCESS.md). The dump runs there,
# inside its db container, over Abraham's own SSH login, so no database
# credential leaves the server:
#
#   PROD_SSH=abraham@<the Droplet's address> ./sync_prod_db.sh

set -euo pipefail

PROD_SSH="${PROD_SSH:-}"
PROD_DIR="${PROD_DIR:-/srv/lumenviae}"

LOCAL_HOST="${LOCAL_HOST:-localhost}"
LOCAL_USER="${LOCAL_USER:-postgres}"
LOCAL_PASSWORD="${LOCAL_PASSWORD:-postgres}"
LOCAL_DB="${LOCAL_DB:-lumen_viae_dev}"

SNAPSHOT_DIR="priv/repo/snapshots"
SNAPSHOT="$SNAPSHOT_DIR/prod-$(date +%Y%m%d-%H%M%S).sql"

# The dump is made by production's own pg_dump, as plain SQL rather than the
# custom format, so it can be replayed into an older local server.
# Homebrew's keg-only libpq carries an up-to-date client for the restore, so
# prefer it and fall back to whatever is on PATH.
LIBPQ_BIN="/opt/homebrew/opt/libpq/bin"
if [[ -x "$LIBPQ_BIN/pg_dump" ]]; then
  PSQL="$LIBPQ_BIN/psql"
  CREATEDB="$LIBPQ_BIN/createdb"
  DROPDB="$LIBPQ_BIN/dropdb"
else
  PSQL="psql"
  CREATEDB="createdb"
  DROPDB="dropdb"
fi

ASSUME_YES=0
DUMP_ONLY=0
for arg in "$@"; do
  case "$arg" in
    -y|--yes) ASSUME_YES=1 ;;
    --dump-only) DUMP_ONLY=1 ;;
    -h|--help) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

# The restore target must be a local database. A mistyped or inherited
# LOCAL_HOST cannot be allowed to point the drop-and-restore at anything
# reachable over the network.
case "$LOCAL_HOST" in
  localhost|127.0.0.1|::1) ;;
  *)
    echo "Refusing to run: LOCAL_HOST is '$LOCAL_HOST', which is not local." >&2
    echo "This script only ever restores into a database on this machine." >&2
    exit 1
    ;;
esac

if [[ -z "$PROD_SSH" ]]; then
  echo "Set PROD_SSH to the Droplet's login, e.g. PROD_SSH=abraham@<address>." >&2
  exit 1
fi

mkdir -p "$SNAPSHOT_DIR"

# Oban's tables come across empty. Production's waiting jobs restored into
# dev would be run by ./dev.sh as well as by production, and a narration
# job run twice is paid for twice; the id sequence is left behind too, so
# dev's job ids never repeat production's.
echo "Dumping production over $PROD_SSH (read only)..."
ssh "$PROD_SSH" "cd '$PROD_DIR' && IMAGE=unused-by-exec docker compose exec -T db pg_dump \
  --username=lumen_viae \
  --dbname=lumen_viae \
  --format=plain \
  --no-owner \
  --no-privileges \
  --exclude-table-data=oban_jobs \
  --exclude-table-data=oban_jobs_id_seq \
  --exclude-table-data=oban_peers" > "$SNAPSHOT" || { rm -f "$SNAPSHOT"; echo "The dump failed; nothing restored." >&2; exit 1; }

echo "Snapshot written: $SNAPSHOT ($(du -h "$SNAPSHOT" | cut -f1))"

if [[ "$DUMP_ONLY" == "1" ]]; then
  echo "Dump only, nothing restored."
  exit 0
fi

if [[ "$ASSUME_YES" != "1" ]]; then
  echo
  echo "About to DROP and recreate '$LOCAL_DB' on $LOCAL_HOST."
  echo "Anything currently in the local database is lost."
  read -r -p "Continue? [y/N] " reply
  [[ "$reply" == "y" || "$reply" == "Y" ]] || { echo "Stopped."; exit 0; }
fi

export PGPASSWORD="$LOCAL_PASSWORD"

echo "Recreating $LOCAL_DB..."
"$DROPDB" --host="$LOCAL_HOST" --username="$LOCAL_USER" --if-exists "$LOCAL_DB"
"$CREATEDB" --host="$LOCAL_HOST" --username="$LOCAL_USER" "$LOCAL_DB"

# A modern pg_dump emits session settings the older local server has never
# heard of, and an unknown SET aborts the restore. transaction_timeout
# arrived in Postgres 17; drop it rather than relaxing ON_ERROR_STOP, so a
# genuine failure still stops the restore.
sed -i '' '/^SET transaction_timeout = /d' "$SNAPSHOT"

echo "Restoring..."
"$PSQL" \
  --host="$LOCAL_HOST" \
  --username="$LOCAL_USER" \
  --dbname="$LOCAL_DB" \
  --quiet \
  --set=ON_ERROR_STOP=1 \
  --file="$SNAPSHOT" >/dev/null

echo
echo "Done. '$LOCAL_DB' now matches production as of $(date '+%Y-%m-%d %H:%M')."
echo "Edits made locally stay local; nothing in this script writes to production."
