#!/usr/bin/env bash
set -euo pipefail
FIXTURE="$1"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export STATE="$REPO_ROOT/tests/fixtures/$FIXTURE/state"

if [ ! -d "$STATE" ]; then
  echo "Fixture not found: $STATE" >&2
  exit 1
fi

# Both env var (STATE) and inline path are passed — engine honors STATE if set; the
# inline path is a belt-and-suspenders for prompts where env-var resolution drifts.
ACTUAL="$REPO_ROOT/tests/fixtures/$FIXTURE/actual.md"
if ! claude -p "Run move-the-needle engine non-interactively. STATE=$STATE. Read state from \$STATE, projects from config.yml in that directory. Compute today's pick using the ranking algorithm in needle-engine SKILL.md. Render the brief-with-reasoning format. Write the result to stdout. Read-only on the registry — do not modify any project files." \
  > "$ACTUAL"; then
  rc=$?
  echo "claude -p failed (exit $rc). actual.md may be empty or partial." >&2
  echo "--- partial actual.md follows ---" >&2
  cat "$ACTUAL" >&2 || true
  exit $rc
fi

# Strip the date header from both before diffing so today's date doesn't cause spurious failures.
strip_date() { sed -E 's/^# Move the Needle — [0-9]{4}-[0-9]{2}-[0-9]{2}/# Move the Needle — DATE/' "$1"; }

# `diff` returns 1 when files differ; we want to print the diff and continue, so `|| true` is required.
echo "--- diff (expected vs actual, dates normalized) ---"
diff -u <(strip_date "$REPO_ROOT/tests/fixtures/$FIXTURE/expected.md") <(strip_date "$ACTUAL") || true
