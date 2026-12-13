# CI and the deploy gate

Every push to `main` runs the checks in `.github/workflows/ci.yml` and
deploys nothing. **Deploying is by hand**, so several merges can go out
together: "Run workflow" on `main` from the Actions tab, or

```sh
gh workflow run ci.yml --ref main
```

That run deploys the tip of `main` once the blocking checks pass. If that
commit already passed them in its own push run, and the image that run
built is in GHCR, it skips them and deploys at once (see "A fast deploy",
below); otherwise it runs them first. Either way it deploys it to the Droplet from the same run and checks production with
`bin/post-deploy-check`. Nothing else deploys: there is no second workflow
to race it. Merged work is not live until someone runs the deploy.

On a pull request CI runs **once per batch**: while the PR is a draft every
job is skipped, and the checks run when it is marked ready for review, then
again on each push after that. Build a batch up as a draft, merge
`origin/main` into it, and mark it ready (`gh pr ready <n>`) when it is
done. Branch protection on `main` reads that run, the pull request's own,
on its latest commit. Wait for it to finish, its jobs actually run,
before merging: the draft's skipped checks count as passing, so a PR
merged the moment it is marked ready could go in unchecked. A run started by hand from the Actions tab
(`gh workflow run ci.yml --ref <branch>`) still works for a quick look, but
GitHub does not count it for a pull request, so it cannot unblock a merge.
After the deploy, watch production as docs/DEPLOY_WATCH.md says.

## What runs

| Job | PR (ready, not draft) | Push to main, and the deploy run | Gates the deploy | Catches |
| --- | --- | --- | --- | --- |
| Test | yes | yes | yes | Compile warnings, `mix.lock` drift or unused entries, resources out of step with migrations and snapshots, any failing test (including the GraphQL schema pin and the architecture rules) |
| Assets build | yes | yes | yes | A broken Tailwind or esbuild build |
| Release build (docker) | yes | yes | yes | A break only the production build shows: `docker build .` runs the Dockerfile, which compiles with `MIX_ENV=prod`, builds the assets and assembles the release |
| Dependency audit | yes | yes | no | Retired Hex packages and known-vulnerable dependencies |
| Format (changed files) | yes | no | no | Files the branch changed against `main` that are not formatted |
| Credo, Sobelow | yes | yes | no | Report only: counts in the run summary, never a failure |

Versions come from the `Dockerfile` (`ELIXIR_VERSION`, `OTP_VERSION`), so CI
builds with what production builds with. The database is Postgres 17, the
version production runs. Dependencies and `_build` are cached per toolchain
and `mix.lock`.

### Why the deploy is a job in the same workflow

`deploy` is a job with `needs: [test, assets, docker]`, in `ci.yml`. The alternative,
a separate workflow started by `workflow_run`, would work too but is worse
here: the two runs are separate objects in the Actions tab, the deploy has to
check out the right commit by hand, and two quick merges can finish their CI
out of order and deploy the older commit last. In one workflow the graph shows
the gate and a failing check leaves `deploy-vm` skipped.

The audit is left out of `needs` on purpose. Advisory databases change daily,
so that check can turn red with no change of ours, and an unrelated hotfix
should not wait on it. To make it a condition, add `audit` to `needs` on the
`deploy-vm` job.

### A fast deploy

A deploy run used to take about eight minutes: every check again, the
release built once by the `docker` job and a second time by `deploy-vm`,
then the restart and the production checks. Now:

- **The release is built once.** On `main` (a merge, or a deploy run that
  has to check) the `docker` job pushes the image it built to
  `ghcr.io/abrahamrodri/lumenviae:<sha>`, and `deploy-vm` deploys that
  image. It builds nothing; if the image is missing it stops before
  touching the VM. Pull requests push nothing.
- **A commit is checked once.** On a deploy run the first job, `Already
  checked?` (`preflight`, `.github/scripts/already-checked.sh`), looks for
  the commit's push run. If its latest attempt passed `Test`, `Assets
  build` and `Release build (docker)` and its image is in GHCR, every check
  job is skipped and `deploy-vm` goes straight to the VM: about two
  minutes, most of it the restart and the production checks. If the push
  run is still running, failed, or cannot be read, the deploy run checks
  and builds everything itself, as before (about four and a half minutes
  now, with the second build gone).

So the quickest deploy is the one started after the latest merge's CI has
gone green. The tip check, the migrations and both production checks are
unchanged. Each merge to `main` now leaves an image in GHCR; GHCR keeps
them until they are deleted from the package's page.

### The deploy only ever moves forward

Every deploy runs `/app/bin/migrate` first (`docker compose run --rm app /app/bin/migrate`).
Re-running an older deploy run would therefore deploy its commit over a
newer one, after the newer one's migrations had already run. So the deploy job
starts with `.github/scripts/is-main-tip.sh`, which compares the run's commit
with the tip of `main` on GitHub. If they differ it logs a notice, "Not
deploying <sha>: main is now at <tip>", skips the deploy steps and the job still
shows green. If the tip cannot be read it fails and nothing deploys. Run the
deploy again to ship the newer tip.

Every action is pinned to a full commit SHA with its version in a comment.

### Where it deploys: HOSTING

The repository variable `HOSTING` must be `vm` for `Deploy to the VM` to
run; unset, nothing deploys. (The `Deploy to Fly` job was removed on 23 Nov
2026, after Fly's database was destroyed.) The release image goes to GHCR
and the VM in `deploy/vm/` restarts on it, with the same tip check and the same two production
checks. Each VM deploy also copies `deploy/vm/bin/` and
`deploy/vm/systemd/` (the nightly backup to R2 and its restore test) to
the server. Setting it is part of the hosting switch (`deploy/vm/README.md`,
`docs/HOSTING_RECIPE.md`), never a step on its own.

### Repository settings the workflow cannot set

The gate stops a red `main` from deploying. To stop a red PR from reaching
`main` at all, protect the branch: Settings, Branches, a rule for `main`,
"Require status checks to pass", and select `Test`, `Assets build`,
`Release build (docker)`, `Dependency audit` and `Format (changed files)`.

## Reading a failure

Open the failed run, open the red job, and expand the red step. The step name
says which gate failed.

| Step | Meaning | Fix |
| --- | --- | --- |
| Fetch dependencies | `mix.exs` and `mix.lock` disagree | Run `mix deps.get` and commit `mix.lock`. After a rebase, regenerate it the same way; never hand-merge it |
| No unused entries in mix.lock | A dependency was removed from `mix.exs` but not the lock | `mix deps.unlock --unused` |
| Compile with warnings as errors | A compiler warning, printed above the failure | Fix the warning |
| Resources, migrations and snapshots agree | A resource changed without `mix ash.codegen <name>`, or generated files were edited by hand | Run `mix ash.codegen <name>`, read the generated migration, commit it |
| Test | A test failed; the failing test and its diff are in the log | Reproduce with the commands below |
| Assets build | Tailwind or esbuild failed; its error is in the log | Run `mix assets.deploy` locally |
| Build the image from the Dockerfile | The production build failed; the failing Dockerfile step is the last one in the log. CI pulls the base images from `mirror.gcr.io` (the `REGISTRY` build arg) and uses Docker Hub only if the step before warns that the mirror lacks them; a `429 Too Many Requests` then is Docker Hub's rate limit, so re-run the job | Run `docker build .` locally, then `docker rmi` the image. `MIX_ENV=prod` is blocked in this repo's tooling, so build through Docker rather than `mix`. CI and the Droplet run amd64; on Apple Silicon `docker build .` builds arm64, and `--platform linux/amd64` builds under emulation, which the builder stage's `ERL_FLAGS="+JMsingle true"` makes work |
| Is this commit still the tip of main? | Not a failure: a notice that the run was skipped because `main` moved on. A real failure means GitHub could not be reached | Re-run the job, or see Re-running |
| Dependency audit | A dependency is retired or has a published advisory; the log names it | Upgrade it; Dependabot usually has the PR open |
| Format (changed files) | The log lists the files and prints the `mix format` command | Run that command and push |

To reproduce the blocking checks locally, with your own test partition so you
do not touch another worktree's database, `mix check` runs the compile, the
codegen check, the format check on the files the branch changed and the
suite, in that order. By hand:

```
export MIX_TEST_PARTITION=<yours> MIX_ENV=test
mix deps.get --check-locked
mix deps.unlock --check-unused
mix compile --force --warnings-as-errors
mix ash.codegen --check
mix test --warnings-as-errors
mix assets.deploy   # then: git clean -fdq priv/static
```

If a test fails on CI and passes locally, check for a seed-dependent or
ordering-dependent test first: re-run with the seed printed at the top of the
log, `mix test --seed <n>`.

## Re-running

- A flaky or infrastructure failure on a pull request's run: open the run
  and choose "Re-run failed jobs".
- A flaky failure on a deploy run: while its commit is still the tip of
  `main`, "Re-run failed jobs" re-evaluates `deploy`, and a retry that passes
  deploys without a new commit. If `main` has moved on, the re-run passes its
  checks but `deploy` logs "Not deploying" and does nothing, by design: start
  a new deploy run instead.
- A deploy that failed after the checks passed (a Droplet or GHCR outage, say): the same
  rule. While the commit is the tip, "Re-run failed jobs" re-runs only
  `deploy`; otherwise start a new deploy run.
- To redeploy an older commit on purpose, revert on `main` and run the
  deploy: the revert is the new tip.
- Stale cache suspected: Actions, Caches, delete the entry beginning `mix-`,
  then re-run. The next run rebuilds it.

## Formatting

The repo is not format-clean, so a repo-wide check would fail every PR. The
format job checks only the `.ex`, `.exs` and `.heex` files the PR changed. If
a PR touches a file that is not yet formatted, that PR formats that file.

Never run a bare `mix format` in an unrelated PR; it rewrites dozens of files.

To retire this check, land one commit that formats everything, then replace
the job's body with `mix format --check-formatted`:

```
git switch -c chore/format-repo origin/main && mix format && git commit -am "Format the whole repo" && echo "$(git rev-parse HEAD)  # mix format" >> .git-blame-ignore-revs
```

Do it when no other branch is open, since it conflicts with all of them. After
it merges, `git config blame.ignoreRevsFile .git-blame-ignore-revs` keeps
`git blame` useful.

## Report-only tools

Credo and Sobelow run on every run and never fail it. Open the run's Summary
tab for the counts and the job log for each finding. Each is a candidate to
become blocking once its current findings are fixed or consciously accepted.
Sobelow records accepted ones with `mix sobelow --mark-skip-all`, which writes
`.sobelow-skips`; it then blocks with
`mix sobelow --skip --exit --threshold medium`. Credo blocks with
`mix credo` (its exit status is non-zero on any issue) once the current ones
are fixed.

## Dependabot

`.github/dependabot.yml` opens weekly pull requests, on Mondays, for Hex
dependencies (the Ash and Phoenix families grouped, minor and patch only) and
for GitHub Actions, including the local `setup-elixir` action. Actions are
pinned to a commit SHA with a `# vX.Y.Z` comment, and Dependabot updates both
together, so review its action PRs like any dependency change. They open ready
for review, so their CI runs at once, as before. Merging one to `main` ships with the next deploy, like any other merge.

## Keeping the suite fast

The suite runs async modules first, eight at a time, then the `async:
false` ones one by one. `mix test --slowest-modules 30` shows where the
time goes. What has mattered:

- **Fixed keys go in a group, not in `async: false`.** Modules that insert
  rows with fixed unique keys wait on each other in Postgres, and deadlock
  when they insert several in different orders. ExUnit's groups
  (`async: true, group: :name`, Elixir 1.18) run a group's modules one at a
  time but beside every other async module. Two exist:
  `:real_mysteries` (the real `joyful_1` to `seven_sorrows_7`,
  `LumenViae.Test.Mysteries`) and `:prayer_book` (bringing the Prayer Book
  in). Other async tests give their mysteries an order of 100 or more.
  ExUnit starts a group only after the ungrouped async modules are taken,
  so a group's chain is the suite's tail: keep it short.
- **A test that edits the Prayer Book opens it with
  `LumenViae.Test.PrayerBook.open!/0`**, which brings it in through the
  action once per run and writes the same rows back for every later test.
  Only the tests of bringing it in call `Rosary.open_prayer_book/1`.
- `async: false` stays for what is global: application env
  (`LumenViae.Test.EnvStub`), named processes, the rate limits.

## Not done yet

- **The deploy key in a protected environment.** The VM's deploy secrets
  (`VM_SSH_KEY` and its pair) are readable by any workflow in the
  repository. Moving them to a `production` environment limited to `main`
  is the owner's step. (The Fly deploy job and its `FLY_API_TOKEN` use were
  removed on 23 Nov 2026; the secret itself is the owner's to delete.)
