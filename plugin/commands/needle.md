---
name: needle
description: Show today's move-the-needle pick. Reads the cached today.md if it's fresh; otherwise computes live via the needle-engine skill.
---

If `$HOME/.claude/move-the-needle/config.yml` does not exist, emit `move-the-needle isn't set up yet. Run /needle-setup.` and exit. Do not proceed with the rest of this command.

1. Resolve `<state>`: use the `STATE` environment variable if set; otherwise default to `$HOME/.claude/move-the-needle`.
2. If `<state>/today.md` does not exist, jump to step 5.
3. Read the first non-empty line of `<state>/today.md`. If it does NOT match `# Move the Needle — YYYY-MM-DD`, treat the cache as corrupt and jump to step 5.
4. Parse the date from step 3's matched line. Determine the cache TTL: read `<state>/config.yml` and look for the `freshness.briefing_ttl_hours` key. If the file does not exist, the file is unparseable, or the key is absent, default the TTL to 12 hours. If both (a) the parsed date equals today AND (b) the file's mtime is within the resolved TTL hours: display the file's contents and exit. Otherwise, continue to step 5.
5. Invoke the needle-engine skill to compute today's pick. The engine writes `<state>/today.md` itself. Display the result.

The cache-miss path (step 5) invokes the engine in read-only mode on the project registry. The engine writes only `<state>/today.md` during this flow — never `<state>/projects/*` or `<state>/overrides.jsonl`. Registry edits happen only via `/needle-update` (project state) and `/needle-pick` (override jsonl), and only after explicit user `y` confirmation. See the `## Write today.md` section in `plugin/skills/needle-engine/SKILL.md` for the engine-side statement of this rule, and Task 19 for the full read-only contract that ties the two together.
