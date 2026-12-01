#!/usr/bin/env bash
# Decides whether a deploy run can skip the checks: true only when this exact
# commit has already passed them in its push-to-main run, and the release
# image that run built is in GHCR.
#
# Usage: already-checked.sh <sha> <image>
#
# Needs GH_TOKEN (actions: read) and GITHUB_REPOSITORY, and a `docker login
# ghcr.io` already done (packages: read) so the private image can be seen.
#
# Writes checked=true or checked=false to $GITHUB_OUTPUT (stdout when unset).
# Anything it cannot read counts as false, so the deploy run then checks and
# builds everything itself, as it always did. It never fails the run.
set -uo pipefail

sha="${1:?usage: already-checked.sh <sha> <image>}"
image="${2:?usage: already-checked.sh <sha> <image>}"
out="${GITHUB_OUTPUT:-/dev/stdout}"
repo="${GITHUB_REPOSITORY:?}"

# The jobs a deploy waits for, by their names in ci.yml.
required=("Test" "Assets build" "Release build (docker)")

not_checked() {
  echo "::notice::Running every check on $sha: $1"
  echo "checked=false" >> "$out"
  exit 0
}

runs="$(gh api "repos/$repo/actions/workflows/ci.yml/runs?head_sha=$sha&event=push&branch=main&per_page=20" \
  --jq '.workflow_runs[].id' 2>/dev/null)" || not_checked "could not list its runs."
[ -n "$runs" ] || not_checked "no push run of main for this commit (has it been merged?)."

for run in $runs; do
  # The jobs of the run's latest attempt, so a re-run that passed counts.
  jobs="$(gh api "repos/$repo/actions/runs/$run/jobs?per_page=100" \
    --jq '.jobs[] | "\(.name)\t\(.conclusion)"' 2>/dev/null)" || continue
  passed=true
  for name in "${required[@]}"; do
    if ! printf '%s\n' "$jobs" | grep -qxF "$name"$'\t'"success"; then
      passed=false
      break
    fi
  done
  if [ "$passed" = true ]; then
    if docker buildx imagetools inspect "$image" >/dev/null 2>&1; then
      echo "$sha passed Test, Assets build and Release build in run $run, and $image is in GHCR: deploying it without rebuilding."
      echo "checked=true" >> "$out"
      exit 0
    fi
    not_checked "its push run $run passed, but $image is not in GHCR."
  fi
done

not_checked "its push run has not passed Test, Assets build and Release build (still running, or failed)."
