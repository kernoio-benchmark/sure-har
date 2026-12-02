#!/usr/bin/env bash
# Shared by the unit-tests and api-docs stages: run a command against this
# slot's own test database, never the slot's development database.
#
# DATABASE_URL in .env.agent.<id> points at agent_<id> (development). Rails
# applies DATABASE_URL to every environment, so a test run with it unchanged
# would purge and reload the development database. Here it is replaced with
# agent_<id>_test; parallel Minitest workers append "-<n>" to that name.
set -euo pipefail

AGENT_ID="${1:?Usage: rails-test-db.sh <agent-id> <command...>}"
shift

: "${DB_PORT:?DB_PORT not set — run through har env verify / run-stage}"
export RAILS_ENV=test
export DATABASE_URL="postgresql://${POSTGRES_USER:-postgres}:${POSTGRES_PASSWORD:-password}@${DB_HOST:-localhost}:${DB_PORT}/agent_${AGENT_ID}_test"
export PLAID_CLIENT_ID="${PLAID_CLIENT_ID:-foo}"
export PLAID_SECRET="${PLAID_SECRET:-bar}"
# Leave Active Record encryption unconfigured, as CI does for the main run.
unset ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT
# The slot's dev-server settings (.env.agent.<id>) must not reach the suite:
# tests assume the managed (not self-hosted) app mode, as in CI.
unset SELF_HOSTED ONBOARDING_STATE APP_URL BINDING PORT

# Create the test database on first use and keep its schema current.
bin/rails db:prepare >/dev/null

exec "$@"
