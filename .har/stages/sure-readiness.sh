#!/usr/bin/env bash
# "Agent usable" smoke for a running slot (HARNESS_READINESS_CMD, run by the
# `readiness` stage): the sign-in page renders, the demo user seeded into the
# template database (user@example.com / Password1!) can sign in over HTTP, and
# the dashboard renders for that session.
set -euo pipefail

AGENT_ID="${1:-${AGENT_ID:?Usage: sure-readiness.sh <agent-id>}}"
PORT="${API_PORT:?API_PORT not set — run through har env verify ${AGENT_ID}}"
BASE="http://localhost:${PORT}"
EMAIL="${SURE_DEMO_EMAIL:-user@example.com}"
PASSWORD="${SURE_DEMO_PASSWORD:-Password1!}"

jar="$(mktemp)"
trap 'rm -f "$jar"' EXIT

page="$(curl -sf -c "$jar" -b "$jar" "${BASE}/sessions/new")" || {
  echo "readiness: GET /sessions/new failed on ${BASE}" >&2
  exit 1
}
token="$(printf '%s' "$page" | grep -o 'name="authenticity_token" value="[^"]*"' | head -1 | sed 's/.*value="//; s/"$//')"
if [ -z "$token" ]; then
  echo "readiness: no authenticity_token on the sign-in page" >&2
  exit 1
fi

location="$(curl -s -o /dev/null -w '%{redirect_url}' -c "$jar" -b "$jar" \
  --data-urlencode "authenticity_token=${token}" \
  --data-urlencode "email=${EMAIL}" \
  --data-urlencode "password=${PASSWORD}" \
  "${BASE}/sessions")"
case "$location" in
  *"/sessions/new"*|"")
    echo "readiness: sign-in as ${EMAIL} did not succeed (redirect: ${location:-none})" >&2
    exit 1
    ;;
esac

code="$(curl -s -o /dev/null -w '%{http_code}' -c "$jar" -b "$jar" "${BASE}/")"
if [ "$code" != "200" ]; then
  echo "readiness: dashboard returned HTTP ${code} after sign-in" >&2
  exit 1
fi
echo "readiness: ${EMAIL} signed in, dashboard HTTP 200 on ${BASE}"
