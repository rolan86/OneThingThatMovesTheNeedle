---
name: needle
description: Show today's move-the-needle pick. Reads the cached today.md if it's fresh; otherwise computes live via the needle-engine skill.
---

1. Resolve `<state>`: use the `STATE` environment variable if set; otherwise default to `$HOME/.claude/move-the-needle`.
2. If `<state>/today.md` does not exist, jump to step 5.
3. Read the first non-empty line of `<state>/today.md`. If it does NOT match `# Move the Needle — YYYY-MM-DD`, treat the cache as corrupt and jump to step 5.
4. Parse the date. If it equals today AND the file's mtime is within `freshness.briefing_ttl_hours` hours from `<state>/config.yml` (default 12):
   - Display the file's contents.
   - Exit.
5. Invoke the needle-engine skill to compute today's pick. The engine writes `<state>/today.md` itself. Display the result.

The `/needle` cache-miss path is read-only on the registry — the engine MUST NOT modify any file under `<state>/projects/` or `<state>/overrides.jsonl` during a live recompute. Only the explicit Update flow (`/needle-update`) and Override flow (`/needle-pick`) write to those files, and only after `y` confirmation. See Task 19 for the full read-only contract.
