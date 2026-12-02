#!/usr/bin/env bash
# "Agent usable" smoke for a running slot: sign in as the demo user seeded
# into the template database (user@example.com / Password1!) and load the
# dashboard. A health check alone does not prove the app can be used.
set -euo pipefail

AGENT_ID="${1:?Usage: login-smoke.sh <agent-id>}"
PORT="${API_PORT:?API_PORT not set — run through har env verify / run-stage}"
BASE="http://localhost:${PORT}"
EMAIL="${DEMO_EMAIL:-user@example.com}"
PASSWORD="${DEMO_PASSWORD:-Password1!}"

jar="$(mktemp)"
trap 'rm -f "$jar"' EXIT

login_page="$(curl -sf -c "$jar" -b "$jar" "$BASE/sessions/new")"
token="$(printf '%s' "$login_page" | grep -o 'name="authenticity_token" value="[^"]*"' | head -1 | sed 's/.*value="//; s/"$//')"
if [ -z "$token" ]; then
  echo "login-smoke: no authenticity_token on $BASE/sessions/new" >&2
  exit 1
fi

status="$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' -c "$jar" -b "$jar" \
  --data-urlencode "authenticity_token=$token" \
  --data-urlencode "email=$EMAIL" \
  --data-urlencode "password=$PASSWORD" \
  "$BASE/sessions")"
case "$status" in
  302\ *sessions/new*|302\ *login*)
    echo "login-smoke: sign-in as $EMAIL was rejected ($status)" >&2
    exit 1 ;;
  302\ *|303\ *) ;;
  *)
    echo "login-smoke: unexpected sign-in response $status" >&2
    exit 1 ;;
esac

code="$(curl -s -o /dev/null -w '%{http_code}' -b "$jar" "$BASE/")"
if [ "$code" != "200" ]; then
  echo "login-smoke: dashboard returned $code after sign-in" >&2
  exit 1
fi
echo "login-smoke: signed in as $EMAIL and loaded the dashboard on $BASE (slot $AGENT_ID)"
