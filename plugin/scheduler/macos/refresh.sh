#!/usr/bin/env bash
set -euo pipefail
STATE="$HOME/.claude/move-the-needle"

# No-op if registry is empty
[ -d "$STATE/projects" ] && [ -n "$(ls -A "$STATE/projects" 2>/dev/null)" ] || exit 0

mkdir -p "$STATE/logs"

LOG="$STATE/logs/refresh-$(date +%F).log"

# --- Why refresh.sh owns the today.md write (preamble-proofing) -------------
# The engine is an LLM prompt. In headless `claude -p` mode it intermittently
# emits a reasoning preamble BEFORE the required `#` H1 header, despite the
# engine's Output discipline forbidding it. Prose alone cannot guarantee the
# discipline, so we make it deterministic on the shell side:
#
#   1. The engine runs in CRON mode (the literal token `non-interactively`
#      triggers it — see needle-engine SKILL.md "## Run mode"). In cron mode the
#      engine writes NOTHING; it emits the brief to stdout only.
#   2. We capture stdout (+stderr) to the log, then strip everything before the
#      first `# Move the Needle` line and write that to today.md.
#
# Because the engine no longer writes today.md directly, any preamble it emits
# lands only in the log, never in today.md. The shell is the single writer.
# --------------------------------------------------------------------------

# Compute fresh briefing in non-interactive Claude.
# --allowed-tools Bash is REQUIRED: the engine's momentum_bonus computation calls
# `git -C <root> log --since=7.days` via the Bash tool. Without this flag, momentum
# silently degrades to 0 — see needle-engine SKILL.md "Live signals" section.
# The literal token `non-interactively` is REQUIRED: it triggers cron mode (the
# read-only, stdout-only path) per SKILL.md "## Run mode". Do not remove it.
#
# `|| true` keeps `set -e` from aborting on a non-zero claude exit — we still want
# to attempt brief extraction from whatever landed in the log, then hit the
# no-header guard below if nothing usable was produced.
claude -p --allowed-tools Bash "Run move-the-needle engine non-interactively. Read state from $STATE,
projects from config.yml. Compute today's pick using the ranking algorithm in
needle-engine SKILL.md. Render the brief-with-reasoning format and emit it to
stdout. Do NOT write any file — emit the brief to stdout only; the scheduler
writes today.md. Read-only on the registry — do not modify any project files." \
  > "$LOG" 2>&1 || true

# Deterministically extract the brief: print from the first DATED `# Move the
# Needle` header onward, discarding any preamble the engine emitted before it.
#
# WHY first-match (not last): the brief body may legitimately repeat the header
# string in quoted lines, runner-up sections, or multi-section status output.
# Latching on the FIRST dated header keeps those intact; last-match would drop
# everything up to the final repeat and truncate a legitimate multi-section brief.
#
# WHY dated-anchor (not bare `# Move the Needle`): the model sometimes QUOTES the
# header in its preamble narration (e.g. `# Move the Needle — example`) before
# emitting the real brief. A bare-substring latch would start at that quote and
# pull preamble garbage into today.md. Anchoring on a `# Move the Needle` line
# that ALSO carries an ISO date skips a merely-quoted header, because the model
# rarely reproduces the exact ISO date in narration; the real header always does.
#
# Portable bracket classes (`[0-9][0-9][0-9][0-9]-...`) are used instead of the
# `{n}` interval quantifier — BSD/macOS awk does not reliably support intervals
# without `--re-interval`, and refresh.sh runs on stock macOS.
BRIEF="$(awk '/^# Move the Needle.*[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/{f=1} f' "$LOG")"

# No-header guard: if the engine errored or emitted only preamble, there is no
# `# Move the Needle` header. Do NOT overwrite today.md — clobbering a good cache
# with garbage is worse than serving a slightly stale-but-valid brief. Mark the
# log and exit non-zero so launchd surfaces the failure.
if [ -z "$BRIEF" ]; then
  echo "[!] refresh: no brief header found in engine output; today.md left unchanged" >> "$LOG"
  exit 1
fi

# Sanity floor: even the empty-registry message is 3 lines (header, blank, body).
# A capture under 3 lines means the engine truncated mid-render — refuse to
# overwrite a good cache with a stub. This runs AFTER the no-header guard so an
# empty BRIEF still hits the no-header path with its specific message; this floor
# only catches the header-present-but-truncated case. `printf '%s\n'` guarantees
# a trailing newline so `grep -c ''` counts lines correctly even when BRIEF lacks
# one (grep -c '' is the portable line counter — matches every line).
if [ "$(printf '%s\n' "$BRIEF" | grep -c '')" -lt 3 ]; then
  echo "[!] refresh: brief too short (<3 lines); today.md not written" >> "$LOG"
  exit 1
fi

# Success: the stripped brief is the sole content of today.md.
printf '%s\n' "$BRIEF" > "$STATE/today.md"
