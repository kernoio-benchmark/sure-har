# .har — Agent Harness

This directory is the **agent harness** for this repository. It lets AI coding agents (Cursor, Claude Code, etc.) run the project in isolated environments with their own ports, database, and verification workflow.

Generated and maintained by [`har`](https://github.com/os-factory/har). Run `har env maintain` when the repo stack changes.

**The harness is how you run this project.** Need the app live — manual testing, a browser session, screenshots? `launch` a slot; don't hand-roll docker/dev-server startup. If a harness command fails, fix the harness or report it — don't silently fall back to ad-hoc commands.

## What's in here

**Yours — the configuration surface** (edit freely; drift tracking records adaptations):

| File | Purpose |
|------|---------|
| `README.md` | This file — index of the harness |
| `harness.env` | Schema-validated config: primary app, ports, agent slot limits, `HARNESS_INFRA_SERVICES`, toolchain provisioning, migrate/seed commands |
| `stages.json` | Registered stages, verification tiers, artifacts, slot limits, gate policy |
| `stages/` | Project-owned stage scripts registered from `stages.json` |
| `hooks/` | Optional lifecycle hooks (`pre-launch.sh`, `post-launch.sh`, `pre-verify.sh`, `pre-teardown.sh`, `post-teardown.sh`) |
| `plugins/` | Optional local plugins (`har plugin create <id>`) |
| `env.template` | Per-agent env vars (expanded into `.env.agent.<id>` at launch) |
| `ecosystem.agent.template.cjs` | PM2 processes for the **primary app only** (expanded at launch) |
| `ecosystem.shared.config.cjs` | Optional — shared app services started once with the infra (only when the repo has supporting services) |
| `docker-compose.agent.yml` | Shared infrastructure containers (services listed in `HARNESS_INFRA_SERVICES`) |
| `.har/README.md` | Detailed instructions for coding agents |
| `STAGES.md` | Stage registry and script-contract guide |
| `justfile` | Optional shortcuts (requires `just`) |

**Generated state** (don't edit — `har env eject` vendors `.har/runtime/`):

| File | Purpose |
|------|---------|
| `manifest.json` | Runtime version, profile, checksums — managed by the har CLI |
| `runs/` | Run history from every entry point — `.har/runs/YYYY-MM-DD/HH-mm-ss_<stageId>_agent-<id>.json` (gitignored) |
| `artifacts/` | Stage outputs: reports, traces, screenshots, logs |

## Quick start

**har CLI or MCP:**

```bash
har env launch 1
har env verify 1
har env verify 1 --full
har env teardown 1
```

In Cursor with HAR MCP configured: use `har_launch_environment`, `har_run_verification`, and `har_teardown_environment`.

CLI and MCP are the only entry points. `har env eject` vendors the runtime into
`.har/runtime/` for offline ownership (`node .har/runtime/har.cjs env …`).

Read **`stages.json`** for registered stages and **`verificationStages`** for the expected pass set.

## Environment

The primary app (`HARNESS_PRIMARY_APP=sure`) is the Sure Rails monolith. Each slot runs
it as `Procfile.dev` does, as three PM2 processes: Puma (`web`), the Tailwind
watcher (`css`) and Sidekiq (`worker`).

| | |
|--|--|
| **Agent ID** | `<id>` |
| **App (UI + API)** | `http://localhost:${API_PORT}` — Puma serves both; `FE_PORT` is allocated by the profile but unused |
| **Health** | `http://localhost:${API_PORT}/up` (`rails/health#show`) |
| **Database (dev)** | `agent_<id>` on `localhost:${DB_PORT}`, cloned from `template_sure_har` |
| **Database (tests)** | `agent_<id>_test` (+ `agent_<id>_test-<n>` per parallel worker), created by the test stages |
| **Redis** | `redis://localhost:16690/<id>` (logical database = slot id) |
| **Demo login** | `user@example.com` / `Password1!` (onboarded family, no accounts) |
| **Work dir** | Fresh session worktree per launch — see the launch output or `.har/slots/agent-<id>.json` |

**Never edit the main checkout** — launch FIRST, then make ALL file edits under the work dir from the launch output. Ruby edits reload in development; use `har env agent <id> restart` if a change doesn't take (initializers, gems, Sidekiq jobs). An occupied slot always blocks a new launch — run `har env teardown <id>` (or `complete`) first, then launch again.

This slot runs **only the primary application**. Postgres and Redis run once, shared by all slots — `har env setup-infra` (run by launch) manages them; never start them yourself.

```bash
har env agent <id> status
har env agent <id> logs web      # or css / worker
har env agent <id> health
```

### Toolchain

- **Ruby** comes from `.ruby-version` (currently 3.4.13) and must be on `PATH` when
  `har` runs (rbenv, mise, asdf or chruby shims). HAR's `ruby` ecosystem records
  `RUBY_BIN` / `BUNDLE_BIN` but does not install Ruby. With mise, `.ruby-version` is
  only honoured when idiomatic version files are enabled for ruby; otherwise export
  `MISE_RUBY_VERSION=$(cat .ruby-version)`.
- **Node 24** (Biome, design tokens): `npm` on `PATH`.
- `HARNESS_INSTALL_CMD` runs `bundle install`, `npm install` and `npm run tokens:build`
  (as `bin/setup` does) on every launch.
- System libraries: `libpq` and `libvips`, as in CI.

## Verification contract

`.har/stages.json` `verificationStages`, in order. They mirror `.github/workflows/ci.yml`
and the pre-PR checklist in `docs/llm-guides/development.md`.

| Stage | Tier | Command | Mirrors |
|-------|------|---------|---------|
| `boot` | quick | `bin/rails zeitwerk:check` | app eager-loads |
| `api-health` | quick | `GET /up` on the slot's Puma port | — |
| `lint-ruby` | full | `bin/rubocop` | CI `lint` |
| `lint-erb` | full | `bundle exec erb_lint --lint-all` | pre-PR checklist |
| `lint-js` | full | `npm run lint` (Biome) | CI `lint_js` |
| `brakeman` | full | `bin/brakeman --no-pager --quiet` | CI `scan_ruby` |
| `unit-tests` | full | `stages/unit-tests.sh`: `bin/rails test:prepare`, `bin/rails test`, then the encryption tests with throwaway keys | CI `test_unit` |
| `api-docs` | full | `bundle exec rspec` (rswag, documentation only) | CI `test_api_docs` |
| `readiness` | full | `stages/login-smoke.sh`: sign in as the demo user, load the dashboard | agent usable |

`unit-tests` and `api-docs` go through `stages/rails-test-db.sh`, which points
`DATABASE_URL` at `agent_<id>_test` and drops the slot's dev-server settings
(`SELF_HOSTED`, …). Rails applies `DATABASE_URL` to every environment, so running the
suite with the slot's own value would purge the development database.

**Not covered locally** (CI still runs them):

- **System tests** (`test/system`, Selenium + Chrome) — need Chrome and chromedriver,
  which the harness does not provision. Run `DISABLE_PARALLELIZATION=true bin/rails test:system`
  yourself when a change touches a critical UI flow and Chrome is available.
- **`bundler-audit check --update`** and **`bin/importmap audit`** — they query
  advisory databases over the network, so their result depends on the day, not the tree.

Full verify takes about 10 minutes on a 14-core machine (the Minitest suite is ~7 min).

## Definition of done

- [ ] Full verification returns `"status": "pass"` (`har env verify <id> --full`, MCP `har_run_verification` with `full: true`, or `har env verify <id> --full`)
- [ ] The slot is agent-usable for this repo's documented smoke workflow, not only health-check green
- [ ] Full verify runs every registered stage in `stages.json` `verificationStages` (Playwright, custom checks, …) — when `stages/browser-e2e.sh` exists, adapt specs under `tests/` for UI changes
- [ ] New behavior has automated test coverage (unit and/or browser as appropriate)
- [ ] Changes committed **in the session worktree** with a clear message
- [ ] The user got the preview URLs to test the app themselves
- [ ] Present session handoff (summary, branch, preview URLs) and **wait for user** before `complete`, push, or PR
- [ ] On user approval of the default: push + open PR (when `gh`/GitHub MCP available), then `har env complete <id>` (or MCP `har_complete_environment`) — reuse last passing full validation + teardown, branch kept. Pass `--verify` / `verify: true` if the tree may have changed.

### Session handoff

After full verify and commit, stop and propose next steps. Never autonomously run
`complete`, `teardown`, `git push`, or open a PR. **Default recommendation:** when
`gh` or GitHub MCP is available, complete the slot **and** open a PR (push → PR →
`har env complete` / `har_complete_environment`). Offer complete-only or something
else as alternatives. If PR tooling is unavailable, recommend complete and report
the session branch for a manual push. Prefer `complete` over bare `teardown` when
the work succeeded. See `.cursor/rules/har-workflow.mdc` for the handoff shape.

Quick loop during development: MCP `har_run_verification`, `har env verify <id>`, or `har env verify <id>` (smoke + health only; `--full` adds the registered verification stages).

Stages are the harness's single vocabulary for checks: templates and custom stages compile to generic kinds in `.har/stages.json`, and you interact with them only through the registry (`har_run_stage`, `verify`), never stack-specific tooling. Authoring guide: `.har/STAGES.md`.

## Readiness

- **Health**: `har env agent <id> health` (`GET /up`).
- **Agent-usable smoke**: `readiness` stage (`HARNESS_READINESS_CMD`) signs in as
  `user@example.com` / `Password1!` through `/sessions` and expects the dashboard
  (`/`) to answer 200.
- **Credentials/default data**: the template database is seeded once by
  `stages/db-seed.sh`: `bin/rails db:seed` (OAuth applications) then
  `bin/rails demo_data:empty` (demo family with `user@example.com` and
  `partner_user@example.com`, onboarded, no accounts). Every slot clones it.
  For realistic data run `bin/rails demo_data:default` in the work dir with the slot env.
- **Skipped full-dev setup**: no external providers (Plaid, SimpleFIN, OpenAI, …)
  are configured; AI features are off in the self-hosted slot unless you add keys
  to your own `.env.local`.

## Readiness layers

| Layer | What it means here | Where it is encoded |
|-------|--------------------|---------------------|
| Infra ready | `pgvector/pgvector:pg16` and `redis:7-alpine` up; `template_sure_har` migrated and seeded | `docker-compose.agent.yml`, `HARNESS_DB_MIGRATE_CMD` / `HARNESS_DB_SEED_CMD` |
| Slot data ready | `agent_<id>` cloned and `db:prepare`d at launch; test databases created by the test stages; Redis db `<id>` | `har env launch`, `stages/rails-test-db.sh` |
| Process ready | `web`, `css` and `worker` online; `/up` answers | `ecosystem.agent.template.cjs`, `api-health` |
| Agent usable | demo user can sign in and load the dashboard | `readiness` (`stages/login-smoke.sh`) |

## Run history

Every entry point — `har env …` and MCP — runs the same packaged runtime and writes the same records under the main checkout `.har/runs/YYYY-MM-DD/`.

With git worktree slots, verification runs code in the worktree but run JSON stays in the main repo `.har/runs/`. Each record includes `workDir` when a slot is active.

## For coding agents

1. Read repo [`AGENTS.md`](../AGENTS.md)
2. Read this file and `stages.json` — this file is the harness reference:
   slot environment, readiness, definition of done, project commands
3. Drive the harness with HAR MCP tools or `har env …`; never hardcode ports —
   ask `har env agent <id> url`

## Project commands

Run them in the work dir with the slot env (`set -a; . ./.env.agent.<id>; set +a`), or
through the registered stages (`har env run-stage <id> <stage>`).

```bash
bin/rails zeitwerk:check                        # boot
bin/rubocop                                     # Ruby lint
bundle exec erb_lint --lint-all                 # ERB lint
npm run lint                                    # Biome
bin/brakeman --no-pager                         # security scan
.har/stages/rails-test-db.sh <id> bin/rails test test/models/user_test.rb   # focused tests on the slot test DB
.har/stages/rails-test-db.sh <id> bundle exec rspec                        # rswag docs
```

## Architecture

Each agent slot gets isolated app ports. Defaults follow `BASE + (AGENT_ID × HARNESS_PORT_STEP)`; when a default is busy, `har env launch` scans the slot lane (`STEP` increments) and writes the resolved ports to `.env.agent.<id>` and `.har/slots/agent-<id>.json`.

`agentSlots.max` is 3: each full verify runs the Minitest suite on every CPU, so
parallel full verifies compete for the same cores.

| Service | Agent 1 (default) | Agent 2 (default) |
|---------|-------------------|-------------------|
| App (Puma) — `API_PORT` | 3610 | 3620 |
| `FE_PORT` (unused) | 3510 | 3520 |
| Debug | 9210 | 9220 |

## Port & shared services

### Port allocation

| Layer | Scope | Rule | On conflict |
|-------|-------|------|-------------|
| App (Puma) | Per slot | `HARNESS_API_BASE_PORT` (3600) `+ (AGENT_ID × HARNESS_PORT_STEP)` | Scan `STEP` increments within the slot lane |
| `FE_PORT` | Per slot | `HARNESS_FE_BASE_PORT` (3500) `+ (AGENT_ID × STEP)` | Allocated, unused |
| Shared Postgres | Per machine | `db` lane in `HARNESS_INFRA_PORT_LANES`: 15520, scan 15520–15539 | Scan the lane |
| Shared Redis | Per machine | fixed 16690 (`docker-compose.agent.yml`; HAR has no redis lane) | none — free the port |

Resolved ports may differ from the formula when something else is already bound. Always use `har env agent <id> url` or read `.har/slots/agent-<id>.json` — never hardcode ports in app code or tests.

### Shared vs per-slot

| Resource | Model | Configuration |
|----------|-------|---------------|
| Postgres (pgvector) | One shared container; per-slot `agent_<id>` cloned from `template_sure_har`, plus `agent_<id>_test*` | `HARNESS_INFRA_SERVICES="db redis"` |
| Redis | One shared container; logical database `<id>` per slot | `REDIS_URL` in `env.template` |
| Primary application | One PM2 ecosystem per slot (web, css, worker) | `ecosystem.agent.template.cjs` |

### Do not

- Hardcode ports in application code, tests, or agent docs — read them from `.env.agent.<id>` or `har env agent <id> url`
- Run raw `docker compose` for harness infrastructure — use `har env setup-infra` / `har env launch`

## Do not

- Hand-roll docker/dev-server startup — `launch` is how you run the app (manual testing, browser, screenshots included)
- Work around a failing harness command with ad-hoc setup — fix the harness or report the failure
- Hardcode ports — use agent env / `har env agent <id> url`
- Run raw `docker compose` for shared harness infra — use `har env setup-infra`
- Start other services of the repo in your slot — only the primary app runs per-slot; shared services are already running
- Edit `.env.agent.<id>` or PM2 ecosystem files by hand
- Run `verify` before `launch` when health or e2e steps need a running server
- Edit the main checkout — all edits go under the session work dir

## Maintaining this harness

When the project stack changes (new services, different test commands, new env vars):

```bash
har env maintain
```

The authoring agent reconciles the config surface and this README. Review changes before committing.

Customize through the contract — config (`harness.env`), stages (`stages.json` +
`stages/`), hooks (`hooks/`), plugins (`plugins/`). Drive the harness with
`har env …` or MCP. `har env eject` vendors `.har/runtime/` for offline ownership.
`har env doctor` validates the result.

## Session lifecycle

Every `launch` starts a **fresh session**: a new git worktree from the **main
checkout's current HEAD** at
`~/worktrees/<base-branch>-<sha4>-har-agent-<id>-<rand4>`, on a branch of the same name.
Switch that checkout to your intended base before launch. The session is recorded in
`.har/slots/agent-<id>.json` (the slot registry) — status, verify, and teardown resolve
the work dir through it. Make ALL file edits under the work dir printed by launch,
never in the main checkout.

- Occupied slots always block a new launch: `har env complete <id>` (or `teardown <id>`),
  then `har env launch <id>`. A new launch never chooses `main` for you — switch the
  main checkout to your intended base first.
- When every slot is occupied, do not pick one to free on your own. Run
  `har env status` and give the user a slot-by-slot summary: branch, bound work
  unit, what the session achieves, last verify, and whether its commits are merged,
  pushed, or unpushed (`git log <base>..<branch>`, PR state). Recommend which slot
  to close — merged or abandoned work with nothing left to do first; never one with
  unpushed commits — and free it with `complete` / `teardown` only after approval.
- `teardown` removes the worktree but **keeps the session branch** so you can push it
  or open a PR (`--delete-branch` to drop it).
- If launch fails after creating a worktree/env file, the registry records `status: failed`.
  Resume it instead of starting fresh: `har env launch <id> --resume` or `har env recover <id>`.
- `har env complete <id>` finishes a session: reuses the last matching passing
  full validation, then teardown — branch kept. Pass `--verify` to re-run full
  verify if the tree may have changed.
- `--no-worktree` runs the slot from the repo root instead (single-agent mode).
