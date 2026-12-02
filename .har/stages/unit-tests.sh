#!/usr/bin/env bash
# Full Minitest suite, as CI's test_unit job runs it: every *_test.rb except
# system, dummy and fixture tests (what a plain `bin/rails test` selects),
# then the encryption tests again with throwaway Active Record keys.
set -euo pipefail

AGENT_ID="${1:?Usage: unit-tests.sh <agent-id>}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Tailwind build and other test:prepare steps (running files directly skips them).
"$HERE/rails-test-db.sh" "$AGENT_ID" bin/rails test:prepare
"$HERE/rails-test-db.sh" "$AGENT_ID" bin/rails test

mapfile -t files < <(grep -rl --include='*_test.rb' 'encryption_ready?' test | LC_ALL=C sort)
if [ "${#files[@]}" -eq 0 ]; then
  echo "No encryption tests found" >&2
  exit 1
fi
echo "Encryption tests (${#files[@]} files) with throwaway keys"
"$HERE/rails-test-db.sh" "$AGENT_ID" env \
  ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY=test \
  ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY=test \
  ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT=test \
  bin/rails test "${files[@]}"
