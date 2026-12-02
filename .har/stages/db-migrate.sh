#!/usr/bin/env bash
# HARNESS_DB_MIGRATE_CMD: create/migrate the database Rails is pointed at.
# Per slot, .env.agent.<id> sets DATABASE_URL (agent_<id>). For the template
# database, setup-infra only exports PG* variables, which Rails's
# config/database.yml does not read — so build DATABASE_URL from them.
set -euo pipefail
export DATABASE_URL="${DATABASE_URL:-postgresql://${PGUSER}:${PGPASSWORD}@${PGHOST}:${PGPORT}/${PGDATABASE}}"
exec bin/rails db:prepare
