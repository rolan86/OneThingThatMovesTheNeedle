#!/usr/bin/env bash
set -euo pipefail
FIXTURE="$1"
MODE="${2:-brief}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export STATE="$REPO_ROOT/tests/fixtures/$FIXTURE/state"

if [ ! -d "$STATE" ]; then
  echo "Fixture not found: $STATE" >&2
  exit 1
fi

case "$MODE" in
  brief)
    PROMPT="Run move-the-needle engine non-interactively. STATE=$STATE. Read state from \$STATE, projects from config.yml in that directory. Compute today's pick using the ranking algorithm in needle-engine SKILL.md. Render the brief-with-reasoning format. Write the result to stdout. Read-only on the registry — do not modify any project files."
    ;;
  status)
    PROMPT="Run the move-the-needle engine's Status view non-interactively. STATE=$STATE. Read state from \$STATE, projects from config.yml in that directory. Render the portfolio view per the '## Status view (invoked by /needle-status)' section in needle-engine SKILL.md. Write the result to stdout. Read-only on the registry — do not modify any project or state files."
    ;;
  why)
    PROMPT="Run the move-the-needle engine's Why view non-interactively. STATE=$STATE. Read state from \$STATE, projects from config.yml in that directory. Render the score breakdown per the '## Why view (invoked by /needle-why)' section in needle-engine SKILL.md. Write the result to stdout. Read-only on the registry — do not modify any project or state files."
    ;;
  *)
    echo "Unknown mode: $MODE (expected 'brief', 'status', or 'why')" >&2
    exit 1
    ;;
esac

# Both env var (STATE) and inline path are passed — engine honors STATE if set; the
# inline path is a belt-and-suspenders for prompts where env-var resolution drifts.
ACTUAL="$REPO_ROOT/tests/fixtures/$FIXTURE/actual.md"
RAW="$(mktemp)"
trap 'rm -f "$RAW"' EXIT
if ! claude -p "$PROMPT" \
  > "$RAW"; then
  rc=$?
  echo "claude -p failed (exit $rc). actual.md may be empty or partial." >&2
  echo "--- partial output follows ---" >&2
  cat "$RAW" >&2 || true
  cp "$RAW" "$ACTUAL"
  exit $rc
fi

# Deterministically strip any preamble the engine emitted before the H1 header,
# so a drifted preamble doesn't fail the diff (the brief body is what we compare).
#
# WHY first-match (not last): the brief body may legitimately repeat the header
# string in quoted/runner-up lines; latching on the FIRST dated header keeps those
# intact. WHY dated-anchor (not bare `# Move the Needle`): the model sometimes
# QUOTES the header in preamble before the real brief — a bare-substring latch
# would start at the quote. Anchoring on a header that ALSO carries an ISO date
# skips a merely-quoted header (narration rarely reproduces the exact date). The
# `.*[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]` anchor matches all three modes:
# brief (`— 2026-06-07`), status (`— Portfolio status (2026-05-09)`), and why
# (`— Score breakdown (2026-05-10)`) all contain an ISO date after the em-dash.
# Portable bracket classes (no `{n}` interval) for stock BSD/macOS awk.
#
# If no dated header is found (engine drift / error), write the RAW capture so the
# diff shows the failure loudly rather than producing a silently-empty actual.md.
# (No sanity floor here — in tests we WANT a too-short/malformed capture written
# raw so the diff surfaces it; the floor lives only in production refresh.sh.)
STRIPPED="$(awk '/^# Move the Needle.*[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/{f=1} f' "$RAW")"
if [ -n "$STRIPPED" ]; then
  printf '%s\n' "$STRIPPED" > "$ACTUAL"
else
  cp "$RAW" "$ACTUAL"
fi

# Strip the date header from both before diffing so today's date doesn't cause spurious failures.
# Matches the brief header (`# Move the Needle — YYYY-MM-DD`), the status header
# (`# Move the Needle — Portfolio status (YYYY-MM-DD)`), and the why header
# (`# Move the Needle — Score breakdown (YYYY-MM-DD)`). Order matters — more-specific patterns first.
strip_date() {
  sed -E \
    -e 's/^# Move the Needle — Portfolio status \([0-9]{4}-[0-9]{2}-[0-9]{2}\)/# Move the Needle — Portfolio status (DATE)/' \
    -e 's/^# Move the Needle — Score breakdown \([0-9]{4}-[0-9]{2}-[0-9]{2}\)/# Move the Needle — Score breakdown (DATE)/' \
    -e 's/^# Move the Needle — [0-9]{4}-[0-9]{2}-[0-9]{2}/# Move the Needle — DATE/' \
    "$1"
}

# Compare against expected-<MODE>.md if it exists, else fall back to expected.md.
# Warn (only for brief mode) if both files exist — existing brief fixtures use plain
# expected.md, so an accidental expected-brief.md would silently shadow them in CI.
# For non-brief modes, having both is intentional (e.g. single-clear-winner has
# expected.md for brief and expected-why.md for why) — no warning needed.
EXPECTED_MODE="$REPO_ROOT/tests/fixtures/$FIXTURE/expected-$MODE.md"
EXPECTED_DEFAULT="$REPO_ROOT/tests/fixtures/$FIXTURE/expected.md"
if [ -f "$EXPECTED_MODE" ] && [ -f "$EXPECTED_DEFAULT" ] && [ "$MODE" = "brief" ]; then
  echo "[!] Both $EXPECTED_MODE and $EXPECTED_DEFAULT exist for brief mode. Using $EXPECTED_MODE; consider deleting one to avoid shadowing." >&2
fi
if [ -f "$EXPECTED_MODE" ]; then
  EXPECTED="$EXPECTED_MODE"
else
  EXPECTED="$EXPECTED_DEFAULT"
fi

# `diff` returns 1 when files differ; we want to print the diff and continue, so `|| true` is required.
echo "--- diff (expected vs actual, dates normalized) ---"
diff -u <(strip_date "$EXPECTED") <(strip_date "$ACTUAL") || true
