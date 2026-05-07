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
claude -p "Run move-the-needle engine non-interactively. STATE=$STATE. Read state from \$STATE, projects from config.yml in that directory. Compute today's pick using the ranking algorithm in needle-engine SKILL.md. Render the brief-with-reasoning format. Write the result to stdout. Read-only on the registry — do not modify any project files." \
  > "$REPO_ROOT/tests/fixtures/$FIXTURE/actual.md"

# Strip the date header from both before diffing so today's date doesn't cause spurious failures.
strip_date() { sed -E 's/^# Move the Needle — [0-9]{4}-[0-9]{2}-[0-9]{2}/# Move the Needle — DATE/' "$1"; }

echo "--- diff (expected vs actual, dates normalized) ---"
diff -u <(strip_date "$REPO_ROOT/tests/fixtures/$FIXTURE/expected.md") <(strip_date "$REPO_ROOT/tests/fixtures/$FIXTURE/actual.md") || true
