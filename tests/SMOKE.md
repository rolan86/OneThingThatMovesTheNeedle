# Move the Needle — Manual smoke checklist

## Setup and install

[ ] /needle-setup on a fresh Mac → plist installed at ~/Library/LaunchAgents/com.move-the-needle.morning.plist
[ ] /needle-setup re-run → idempotent, no duplicate plist, preserves existing config.yml values
[ ] Pre-setup guard: with no ~/.claude/move-the-needle/config.yml, run /needle → friendly "run /needle-setup first" message (not a crash)

## Registration

[ ] /needle-add <new-project> (type=code) → creates <slug>.md with prompted fields under projects/
[ ] /needle-add <new-project> (type=non-code) → creates <slug>.md, root=null, prompted weight/north_star
[ ] /needle on empty registry → "no projects registered" message

## Pick rendering

[ ] /needle on single-project registry → renders brief with rationale
[ ] /needle a second time within 12h → reads today.md cache, no recompute
[ ] /needle after deleting today.md → recomputes from registry
[ ] /needle with one stale project (last_check_in > 14d ago) → nudge line `(haven't checked in on <slug> in <N>d — /needle-update <slug>)` between H1 and pick
[ ] /needle with all projects blocked → No-clean-pick fallback fires AND staleness nudge is suppressed (only the fallback's `registry probably stale` line appears, not a duplicate above)

## Override and update

[ ] /needle-pick <non-existent> → fuzzy-match suggestion
[ ] /needle-pick <existing> + reason "demo Friday" → proposes deadline edit
[ ] /needle-update apex → reads, prompts with `What's changed since <date>?`, applies one diff with (y/edit/n)
[ ] /needle-update apex → declining the diff (`n`) applies nothing
[ ] /needle-update apex → choosing `edit` allows free-text modification before apply

## Status and introspection

[ ] /needle-status → portfolio + drift line if applicable + status-view stale-check-in nudges
[ ] /needle-why → all candidates with scores, filtered-out outcomes with reasons

## Error handling and graceful degradation

[ ] Malformed YAML in one project file → that project skipped, errors line `[!] errors: 1 — see /needle-status` appears in brief, valid siblings still ranked
[ ] Missing git root for a type=code project → momentum_bonus forced to 0, errors line in brief, brief still renders cleanly
[ ] /needle-status surfaces all accumulated errors with their slugs

## Read-only during cron

[ ] launchctl kickstart gui/$UID/com.move-the-needle.morning → today.md updated, NO project files modified (check `git status` in the registry — should be clean)
[ ] During cron run, /needle-add / /needle-update / /needle-pick are NOT invoked (engine reads only)

## Uninstall

[ ] /needle-uninstall → plist removed via launchctl bootout, state directory survives by default
[ ] /needle-uninstall with `y` to delete state → ~/.claude/move-the-needle/ fully removed
[ ] After uninstall, /needle command fails gracefully via setup-check guard (no crash)

## Scheduler smoke

[ ] launchctl print gui/$UID/com.move-the-needle.morning shows the job
[ ] launchctl kickstart gui/$UID/com.move-the-needle.morning → today.md updated within ~30s
[ ] ~/.claude/move-the-needle/logs/refresh-<date>.log captures the run output
[ ] simulate cron failure (revoke claude auth temporarily) → log captures the error, /needle falls through to live recompute on next invocation
[ ] refresh.sh invocation includes `--allowed-tools Bash` (else momentum_bonus silently drops to 0 — verify by checking refresh.sh contents)

## Fixtures and the clock convention

`scripts/run-fixture.sh <fixture> [mode]` drives a fixture's registry through the
engine and diffs the output against the checked-in expected file. To keep that diff
byte-stable as the real wall clock advances, fixtures pin "today" with a clock file.

**What clock files are.** Each fixture dir may contain a `clock` file (one line,
`YYYY-MM-DD`). run-fixture.sh reads it and injects `NEEDLE_TODAY`, which the engine
honors for ALL registry date math (staleness "Nd ago", "due in N days", created,
last_check_in, recent-activity, the H1 date stamp) per needle-engine SKILL.md
`## Inputs`. Freezing today makes those relative phrasings byte-stable regardless of
the real date. The value is validated against `^[0-9]{4}-[0-9]{2}-[0-9]{2}$`; an
empty/garbage clock file fails loud (exit 1) rather than silently using the system
date.

**When to add one.** Create a `clock` whenever a fixture's expected output contains
relative date phrasing (anything that depends on "today"). Omit it only for fixtures
with no date arithmetic at all (e.g. `empty`).

**Per-mode override.** `clock-<mode>` (e.g. `clock-why`) overrides `clock` for that
mode only. Use it when a mode's expected file was pinned on a different date than the
default `clock` (which serves brief mode and any mode lacking a mode-specific file).

**Avoid Sundays for brief/status clocks.** The engine appends a Sunday-only drift
tail line to the brief and status views, which would break byte-match. why-mode clocks
may be any weekday — the why/score-breakdown view renders no drift line.

**Fixture → mode map** (how each fixture is invoked):

- brief mode (default): all-blocked, deadline-pressure, malformed-yaml, missing-root,
  mixed-code-and-non-code, single-clear-winner, stale-project, tied-scores, empty
- status mode: drift-pattern (its `expected.md` is a status view)
- why mode (in addition to brief): all-blocked, single-clear-winner (the two fixtures
  with an `expected-why.md`)

Limitation: code-root fixtures (single-clear-winner, mixed-code-and-non-code) have a
second date axis — git-log momentum — that `NEEDLE_TODAY` cannot freeze and that
requires the Bash tool (not granted in the harness). Their brief mode is therefore not
fully byte-stable. This is a known, documented limitation.

