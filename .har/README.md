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

| | |
|--|--|
| **Agent ID** | <id> |
| **App (Puma)** | http://localhost:${API_PORT} — the whole Rails app (UI + API); health at `/up` |
| **Database (dev)** | `agent_<id>` on `localhost:${DB_PORT}`, cloned from `template_sure` |
| **Database (test)** | `sure_test_agent_<id>` (+ `sure_test_agent_<id>-<n>` per parallel worker), created by the `unit-tests` stage |
| **Redis** | `redis://localhost:16690/<id>` (shared container, logical DB per slot) |
| **Sign in** | `user@example.com` / `Password1!` (demo family, seeded into the template) |
| **Work dir** | Fresh session worktree per launch — see the launch output or `.har/slots/agent-<id>.json` |

**Never edit the main checkout** — launch FIRST, then make ALL file edits under the work dir from the launch output. Edits there hot-reload in the running slot; use `har env agent <id> restart` if a change doesn't take. An occupied slot always blocks a new launch — run `har env teardown <id>` (or `complete`) first, then launch again.

This slot runs **only the primary application** (`HARNESS_PRIMARY_APP`). External dependencies and any supporting services run once, shared by all slots — `har env setup-infra` manages them; never start them yourself.

Each slot runs three PM2 processes (mirroring `Procfile.dev`): `web` (Puma),
`css` (Tailwind watcher) and `worker` (Sidekiq).

```bash
har env agent <id> status
har env agent <id> logs web
har env agent <id> logs worker
har env agent <id> health
```

**Toolchain:** Ruby must be the version in `.ruby-version` and on `PATH` when you
run `har` (rbenv, mise, asdf, chruby…). HAR's Ruby provisioning uses the first
`ruby`/`bundle` on `PATH`; it does not read `.ruby-version`. `HARNESS_INSTALL_CMD`
runs `bundle install` and `npm install` (biome) in every new work dir.

## Verification contract

Steps in `har env verify` are **project-specific examples** — adapt them to your stack
during scaffold / `har env maintain`. The table describes each tier's intent,
not a fixed command list.

| Mode | Command | Typical steps |
|------|---------|---------------|
| Quick | `har env verify <id>` | `zeitwerk` (boot + eager load), `api-health` (`/up`) |
| Full | `har env verify <id> --full` | quick + `unit-tests`, `encryption-tests`, `api-docs-specs`, `rubocop`, `biome-lint`, `brakeman`, `readiness` |

The full tier mirrors the Rails jobs of `.github/workflows/ci.yml`:

| Stage | Command | CI job |
|-------|---------|--------|
| `unit-tests` | `bin/rails db:create db:schema:load && bin/rails test` (RAILS_ENV=test, slot test DB) | `test_unit` |
| `encryption-tests` | the `encryption_ready?` test files with throwaway Active Record encryption keys | `test_unit` (encryption step) |
| `api-docs-specs` | `bundle exec rspec` (rswag) | `test_api_docs` |
| `rubocop` | `bin/rubocop` | `lint` |
| `biome-lint` | `npm run lint` | `lint_js` |
| `brakeman` | `bin/brakeman --no-pager -q` | `scan_ruby` |
| `readiness` | `.har/stages/sure-readiness.sh`: demo user signs in over HTTP, dashboard 200 | — |

The test stages run with `RAILS_ENV=test`, their own `DATABASE_URL`, and with
`SELF_HOSTED` / `SELF_HOSTING_ENABLED` removed: the slot env file is the
development environment, and the suite assumes managed mode.
They also run with `TZ=UTC`, as CI does: several tests mix `Date.today` (host
time zone) with `Date.current` (UTC), and fail around midnight on a non-UTC
machine.

Not run by the harness: system tests (`test/system`, need Chrome + Selenium;
CI `test_system`), `bundler-audit --update` and `bin/importmap audit` (need the
network and change with upstream advisories). Run them by hand when a change
touches system flows or dependencies.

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

A passing `/up` means Puma booted; "agent usable" here means the demo user can
sign in and see the dashboard.

- **Health**: `har env agent <id> health` (`/up`)
- **Agent-usable smoke**: `readiness` stage (`HARNESS_READINESS_CMD` →
  `.har/stages/sure-readiness.sh`): GET `/sessions/new`, POST `/sessions` as the
  demo user, GET `/` must be 200.
- **Credentials/default data**: `har env setup-infra` builds `template_sure`
  once with `bin/rails db:prepare`, then `db:seed demo_data:default` (SEED=42):
  the "Demo Family" with `user@example.com` / `Password1!`, onboarded and
  subscribed, plus accounts and transactions. Each slot clones it, then
  `db:prepare` applies any newer migrations from the work dir.
- **Skipped full-dev setup**: no Plaid/SimpleFIN/OpenAI/market-data keys — those
  integrations stay unconfigured in slots. `SELF_HOSTED` is not set, so slots run
  in managed mode (the seeded family is subscribed).
- **Rebuilding the template** after a seed change: `psql -h localhost -p <db port>
  -U postgres -c "UPDATE pg_database SET datistemplate=false WHERE datname='template_sure'" -c "DROP DATABASE template_sure"`,
  then `har env setup-infra`.

## Readiness layers

Do not treat a health endpoint as the whole definition of success. Adapt this
section for the repository:

| Layer | What it means | Where to encode it |
|-------|---------------|--------------------|
| Infra ready | Shared services and template data stores exist | `har env setup-infra`, `docker-compose.agent.yml` |
| Slot data ready | Every per-slot data store is created/cloned | `har env launch` |
| Process ready | Primary app is running and health passes | `har env launch`, `har env verify` |
| Agent usable | Login/API/UI smoke works with documented data | `HARNESS_READINESS_CMD`, browser-e2e, `.har/README.md` |

If full local-dev setup is too heavy to run in the harness, document the skipped
steps and add the minimum substitute directly in `.har/` scripts (for example an
idempotent bootstrap for required users/tenants/settings). Health alone is not
enough for UI/auth apps.

## Run history

Every entry point — `./.har/*.sh`, `har env …`, MCP — runs the same packaged runtime and writes the same records under the main checkout `.har/runs/YYYY-MM-DD/`.

With git worktree slots, verification runs code in the worktree but run JSON stays in the main repo `.har/runs/`. Each record includes `workDir` when a slot is active.

## For coding agents

1. Read repo [`AGENTS.md`](../AGENTS.md)
2. Read this file and `stages.json` — this file is the harness reference:
   slot environment, readiness, definition of done, project commands
3. Drive the harness with HAR MCP tools or `har env …`; never hardcode ports —
   ask `har env agent <id> url`

## Project commands

Run these through `har env verify` (the stages above) rather than by hand. For a
single test file inside a slot, source the slot env and override the database:

```bash
cd <work dir> && set -a && . ./.env.agent.<id> && set +a
RAILS_ENV=test DATABASE_URL="postgresql://postgres:password@localhost:${PGPORT}/sure_test_agent_<id>" \
  bin/rails test test/models/account_test.rb
bin/rubocop app/models/account.rb
```

## Architecture

Each agent slot gets isolated app ports. Defaults follow `BASE + (AGENT_ID × HARNESS_PORT_STEP)`; when a default is busy, `har env launch` scans the slot lane (`STEP` increments) and writes the resolved ports to `.env.agent.<id>` and `.har/slots/agent-<id>.json`.

Configure how many slots your machine can run in parallel in `.har/stages.json` (`agentSlots`). Bash scripts and the CLI read that first; `harness.env` keeps legacy `HARNESS_AGENT_SLOT_*` exports in sync via `har env maintain --finalize`.

| Service | Agent 1 (default) | Agent 2 (default) |
|---------|-------------------|-------------------|
| Rails / Puma (`API_PORT`) | 8010 | 8020 |
| `FE_PORT` (allocated, unused — no separate frontend) | 3010 | 3020 |

`agentSlots.max` is 3: each slot runs Puma + Sidekiq + Tailwind, and a full
verify runs the Minitest suite on every CPU.

## Port & shared services

### Port allocation

| Layer | Scope | Rule | On conflict |
|-------|-------|------|-------------|
| App — frontend | Per slot | `HARNESS_FE_BASE_PORT + (AGENT_ID × HARNESS_PORT_STEP)` | Scan `STEP` increments within the slot lane |
| App — API | Per slot | `HARNESS_API_BASE_PORT + (AGENT_ID × STEP)` | Same scan policy |
| Node debug | Per slot | `HARNESS_DEBUG_BASE_PORT` (default 9200) `+ (AGENT_ID × STEP)` | Same scan policy |
| Shared Postgres | Per machine | `db` lane in `HARNESS_INFRA_PORT_LANES` (default 15432) | Scan 15432–15499; resolved port in `.har/state/infra.env` |
| Shared Redis | Per machine | Fixed host port 16690 (`docker-compose.agent.yml`, `env.template`) | None — HAR allocates no lane for redis; free 16690 or change both files |

Resolved ports may differ from the formula when something else is already bound. Always use `har env agent <id>` or read `.har/slots/agent-<id>.json` — never hardcode `3010`, `15432`, etc. in app code or tests.

### Shared vs per-slot

| Resource | Model | Configuration |
|----------|-------|---------------|
| Postgres | One shared container; per-slot `agent_<id>` (dev, cloned from `template_sure`) and `sure_test_agent_<id>*` (test) | `HARNESS_INFRA_SERVICES="db redis"` |
| Redis | One shared container on 16690; logical DB `<id>` per slot (Sidekiq, Action Cable) | `HARNESS_INFRA_SERVICES="db redis"` |
| Primary application | One PM2 ecosystem per slot (isolated ports) | `HARNESS_PRIMARY_APP`, `ecosystem.agent.template.cjs` |
| Internal supporting services | Shared across all slots | `docker-compose.agent.yml` or `ecosystem.shared.config.cjs` |

Shared infra starts once via `har env setup-infra` (also run automatically by `har env launch`). Per-slot databases are cloned in `har env launch`.

### Do not

- Hardcode default ports (`3000`, `15432`, `3847`, …) in application code, tests, or agent docs — read from `.env.agent.<id>`, `agent-cli.sh`, or the slot registry
- Run raw `docker compose` for harness infrastructure — use `har env setup-infra` / `har env launch` so ports are scanned and persisted in `.har/state/infra.env`

### Primary app vs shared services

Each slot runs **only the primary application** (`HARNESS_PRIMARY_APP` in `harness.env`) — the app agents modify. Everything else runs **once**, shared by all slots on fixed ports:

- **External dependencies** (Postgres, Redis, mail, ...): services in `docker-compose.agent.yml`, enabled via the `HARNESS_INFRA_SERVICES` list in `harness.env`, started by `har env setup-infra`.
- **Internal supporting services** (other services of a monolith/monorepo the agent depends on but does not change): either compose services in `docker-compose.agent.yml`, or PM2 processes in an optional `.har/ecosystem.shared.config.cjs` (named `har-shared-<name>`, started by `har env setup-infra`).

Isolation still applies where it matters: each slot gets its own database (`agent_<id>`, cloned from the template DB), ports, and git worktree.

## Do not

- Hand-roll docker/dev-server startup — `launch` is how you run the app (manual testing, browser, screenshots included)
- Work around a failing harness command with ad-hoc setup — fix the harness or report the failure
- Hardcode ports — use agent env / `agent-cli.sh url`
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
