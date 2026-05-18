#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT"

rm -f /tmp/aegis_demo.db /tmp/aegis_demo.db-wal /tmp/aegis_demo.db-shm

python scripts/run_chaos_demo.py
exit_code=$?

rm -f /tmp/aegis_demo.db /tmp/aegis_demo.db-wal /tmp/aegis_demo.db-shm

exit $exit_code
