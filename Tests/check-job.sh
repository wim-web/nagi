#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export NAGI_JOB_DIR="$(mktemp -d)"
trap 'rm -rf "$NAGI_JOB_DIR"' EXIT
job="${1:-scripts/nagi-job}"
"$job" start test 'AI "ビルド"' 08m >/dev/null
f="$NAGI_JOB_DIR/test.json"
test "$(/usr/bin/plutil -extract label raw "$f")" = 'AI "ビルド"'
"$job" list | grep -q 'test:'
"$job" stop test >/dev/null
test ! -f "$f"
if "$job" start bad bad not-a-ttl 2>/dev/null; then exit 1; fi
"$job" run /bin/bash -c 'test -f "$NAGI_JOB_DIR"/run-*.json'
test -z "$(ls -A "$NAGI_JOB_DIR")"
status=0
"$job" run /bin/bash -c 'exit 17' || status=$?
test "$status" = 17
test -z "$(ls -A "$NAGI_JOB_DIR")"
echo "nagi-job OK"
