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

# Fixed-clock injection: freeze "today" so date-locked expected*.md fixtures stay
# date-stable as the real wall-clock advances (mirrors the STATE override above).
# The engine honors NEEDLE_TODAY for ALL registry date math (staleness, due, created,
# last_check_in, recent-activity) per needle-engine SKILL.md ## Inputs.
#
# Resolution: per-mode override THEN default fallback. Why per-mode: why-mode
# expected files were pinned on different dates than brief-mode for the same fixture
# (e.g. clock=2026-05-07 for brief, clock-why=2026-05-10 for why), so a single clock
# can't satisfy both. clock-<MODE> wins if present; otherwise the default `clock`
# (used by brief mode and by any mode without a mode-specific file) applies.
#
# If no clock file exists, NEEDLE_TODAY is left unset and the engine uses the system
# date; the strip_date H1 normalization below still prevents H1 drift (this is how the
# `empty` fixture stays clean without a clock).
#
# NOTE: brief/status clock dates must avoid Sundays — the engine appends a
# Sunday-only drift tail line to those views, which would break byte-match.
# why-mode clocks may be any weekday (the why/score-breakdown view has no drift line).
CLOCK_MODE="$REPO_ROOT/tests/fixtures/$FIXTURE/clock-$MODE"
CLOCK_DEFAULT="$REPO_ROOT/tests/fixtures/$FIXTURE/clock"
if [ -f "$CLOCK_MODE" ]; then
  CLOCK_FILE="$CLOCK_MODE"
elif [ -f "$CLOCK_DEFAULT" ]; then
  CLOCK_FILE="$CLOCK_DEFAULT"
else
  CLOCK_FILE=""
fi
# Both the NEEDLE_TODAY env var AND an inline prompt directive are used (mirroring how
# STATE is passed both ways below): exporting the env var is the authoritative channel
# per SKILL.md ## Inputs, and the inline restatement is a belt-and-suspenders for
# prompts where the subprocess doesn't surface env vars to the model unprompted.
# Validate the extracted clock value: a clock file's mere EXISTENCE is not enough —
# an empty / whitespace-only / blank-first-line / comment-only file would yield an
# empty NEEDLE_TODAY, which makes the inline directive say "is set to [nothing]" and
# lets the engine fall through to the system date (the exact silent-drift hazard this
# whole fixed-clock machinery exists to prevent). If someone created a clock file they
# INTEND a pinned date; an unreadable one is a setup error, not a reason to silently
# use the system clock. Fail loud. (`grep -E` interval `{4}` is portable here — this is
# grep, not BSD awk, so the interval quantifier works on macOS.)
NEEDLE_TODAY_DIRECTIVE=""
if [ -n "$CLOCK_FILE" ]; then
  NEEDLE_TODAY="$(head -n 1 "$CLOCK_FILE" | tr -d '[:space:]')"
  if ! printf '%s' "$NEEDLE_TODAY" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'; then
    echo "Clock file $CLOCK_FILE has no valid YYYY-MM-DD on line 1 (got: '$NEEDLE_TODAY'). Refusing to inject an empty/garbage NEEDLE_TODAY." >&2
    exit 1
  fi
  export NEEDLE_TODAY
  NEEDLE_TODAY_DIRECTIVE=" The NEEDLE_TODAY environment variable is set to $NEEDLE_TODAY; use that as \"today\" for ALL date arithmetic (staleness, due, created, last_check_in, recent-activity, the H1 date stamp) per needle-engine SKILL.md ## Inputs — do NOT use the system date."
fi

case "$MODE" in
  brief)
    PROMPT="Run move-the-needle engine non-interactively. STATE=$STATE. Read state from \$STATE, projects from config.yml in that directory. Compute today's pick using the ranking algorithm in needle-engine SKILL.md. Render the brief-with-reasoning format. Write the result to stdout. Read-only on the registry — do not modify any project files.$NEEDLE_TODAY_DIRECTIVE"
    ;;
  status)
    PROMPT="Run the move-the-needle engine's Status view non-interactively. STATE=$STATE. Read state from \$STATE, projects from config.yml in that directory. Render the portfolio view per the '## Status view (invoked by /needle-status)' section in needle-engine SKILL.md. Write the result to stdout. Read-only on the registry — do not modify any project or state files.$NEEDLE_TODAY_DIRECTIVE"
    ;;
  why)
    PROMPT="Run the move-the-needle engine's Why view non-interactively. STATE=$STATE. Read state from \$STATE, projects from config.yml in that directory. Render the score breakdown per the '## Why view (invoked by /needle-why)' section in needle-engine SKILL.md. Write the result to stdout. Read-only on the registry — do not modify any project or state files.$NEEDLE_TODAY_DIRECTIVE"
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
