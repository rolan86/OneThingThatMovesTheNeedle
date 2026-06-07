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

# Deterministically extract the brief: print from the first `# Move the Needle`
# line onward, discarding any preamble the engine emitted before the H1 header.
# (All brief/status/why headers begin with `# Move the Needle`.)
BRIEF="$(awk '/^# Move the Needle/{f=1} f' "$LOG")"

# No-header guard: if the engine errored or emitted only preamble, there is no
# `# Move the Needle` header. Do NOT overwrite today.md — clobbering a good cache
# with garbage is worse than serving a slightly stale-but-valid brief. Mark the
# log and exit non-zero so launchd surfaces the failure.
if [ -z "$BRIEF" ]; then
  echo "[!] refresh: no brief header found in engine output; today.md left unchanged" >> "$LOG"
  exit 1
fi

# Success: the stripped brief is the sole content of today.md.
printf '%s\n' "$BRIEF" > "$STATE/today.md"
