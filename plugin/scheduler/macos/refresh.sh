#!/usr/bin/env bash
set -euo pipefail
STATE="$HOME/.claude/move-the-needle"

# No-op if registry is empty
[ -d "$STATE/projects" ] && [ -n "$(ls -A "$STATE/projects" 2>/dev/null)" ] || exit 0

mkdir -p "$STATE/logs"

# Compute fresh briefing in non-interactive Claude.
# --allowed-tools Bash is REQUIRED: the engine's momentum_bonus computation calls
# `git -C <root> log --since=7.days` via the Bash tool. Without this flag, momentum
# silently degrades to 0 — see needle-engine SKILL.md "Live signals" section.
claude -p --allowed-tools Bash "Run move-the-needle engine non-interactively. Read state from $STATE,
projects from config.yml. Compute today's pick using the ranking algorithm in
needle-engine SKILL.md. Render the brief-with-reasoning format. Write the result
to $STATE/today.md (overwrite). Read-only on the registry — do not modify any
project files. Output one line of confirmation." \
  > "$STATE/logs/refresh-$(date +%F).log" 2>&1
