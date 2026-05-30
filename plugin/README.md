# Move the Needle

## What it does

A portfolio prioritizer for Claude Code. You register your projects (code repos and non-code work alike), each with a north-star and an outcome backlog, and `/needle` picks the one outcome — across the whole portfolio — that most moves the needle today. The ranking blends closeness-to-shipping with weight, recent activity (git log for code, last check-in for non-code), and deadline pressure. The brief is short on purpose: one pick, one rationale sentence, the next 1–2 steps, and the runners-up. No dashboard, no inbox.

## Prereqs

- macOS (Linux/Windows in v2)
- Claude Code CLI (`claude` on `PATH`)
- `git` (used to read commit activity from code projects)
- Claude Code must be authenticated (run `claude` once interactively before `/needle-setup`, so cron-mode `claude -p` calls won't hit an auth wall on the first morning fire).

## Install

1. Clone this repository somewhere stable (your code dir is fine — the install symlinks back to it):

   ```bash
   git clone <repo-url> ~/code/move-the-needle
   cd ~/code/move-the-needle
   ```

2. Run the symlink installer. It creates `~/.claude/plugins/move-the-needle` as a symlink to the `plugin/` directory in your clone, so `git pull` is the upgrade path; the script refuses to overwrite an existing non-symlink at that path:

   ```bash
   ./scripts/install-symlink.sh
   ```

3. Run the one-time setup wizard inside Claude Code. It detects macOS, asks for your projects root and a cron run-time, writes `~/.claude/move-the-needle/config.yml`, copies `refresh.sh` into place, and installs the launchd job:

   ```
   /needle-setup
   ```

4. Register your first project:

   ```
   /needle-add
   ```

5. Ask for today's pick:

   ```
   /needle
   ```

## First-run walkthrough

A realistic session, top to bottom. User input is shown after the `>` prompt; everything else is what the engine emits.

```
> /needle-setup
Where do you keep your project repos? [default: /Users/you/Desktop/Projects]
> (enter)
Cron run time — hour (0-23) [default 7]: 7
Cron run time — minute (0-59) [default 0]: 0
Dry-run completed (exit 0). Empty registry is expected on first setup; today.md will be created after /needle-add.
Setup complete. Run /needle-add <path-or-name> to register your first project.

> /needle-add
Project name: APEX
Slug: apex (ok? y/n) y
Code or non-code? code
Root path: /Users/you/Desktop/Projects/apex
North-star: Ship the B2B beta to 5 design partners.
Weight (1-5, default 3): 4
Add an initial outcome? y
Outcome title: Wire auth to Stripe checkout
Status (in-progress/planned) [in-progress]: (enter)
Due date (YYYY-MM-DD, blank for none): 2026-06-10
Steps (one per line, blank to finish):
> Stub Stripe customer create
> Map webhook to session
> (enter)
Registered APEX (apex). Run /needle to see today's pick.

> /needle
# Move the Needle — 2026-05-30

**Today: apex — Wire auth to Stripe checkout**

2 steps from done; weighted 4/5; due in 11 days.

Next:
  · Stub Stripe customer create
  · Map webhook to session
```

Later that day, after you ship one of the steps:

```
> /needle-update apex
Current outcomes for apex:
  - Wire auth to Stripe checkout (in-progress, due 2026-06-10, 0/2 steps done)
What's changed since 2026-05-23?
> Finished wiring auth to Stripe checkout — shipped.
Proposed change: apex.md — Wire auth to Stripe checkout: status in-progress → done, move to ## Archived.
(y/edit/n) y
Applied. last_check_in → 2026-05-30. /needle to see how it affects today's pick.
```

## Commands

- `/needle` — Show today's pick. Reads cached `today.md` if fresh; otherwise recomputes live.
- `/needle-add` — Interactive wizard to register a new project (code or non-code).
- `/needle-update [slug]` — Conversational refresh of a project's outcomes. Slug optional; defaults to the stalest active project.
- `/needle-pick <slug> [reason | --silent]` — Override today's pick with a different project. May propose a one-line registry edit so the algorithm learns.
- `/needle-status` — Portfolio view: every project, its outcomes, and stale-check-in nudges.
- `/needle-why` — Show the full ranking math behind today's pick.
- `/needle-setup` — One-time setup wizard. Writes config, installs the macOS launchd job, runs a dry-run refresh.
- `/needle-uninstall` — Remove the launchd job and (optionally) the state directory. Plugin source stays in place.

## File locations

- Plugin source (symlink): `~/.claude/plugins/move-the-needle/`
- State (config, projects, today.md, logs): `~/.claude/move-the-needle/`
- Engine config (ranking weights, schedule): `~/.claude/move-the-needle/config.yml`
- Cached daily brief: `~/.claude/move-the-needle/today.md`
- `/needle-pick` override history (drives drift detection): `~/.claude/move-the-needle/overrides.jsonl`
- Project registry: `~/.claude/move-the-needle/projects/<slug>.md`
- Cron refresh script: `~/.claude/move-the-needle/refresh.sh`
- LaunchAgent: `~/Library/LaunchAgents/com.move-the-needle.morning.plist`
- Refresh logs: `~/.claude/move-the-needle/logs/refresh-<date>.log`
- Raw launchd output (paired with refresh log): `~/.claude/move-the-needle/logs/launchd-stdout.log` and `launchd-stderr.log`

The morning launchd job runs `refresh.sh`, which invokes `claude -p --allowed-tools Bash` to recompute today's brief and overwrite `today.md`. The `--allowed-tools Bash` flag is load-bearing: without it the engine can't run `git log` and the momentum bonus silently drops to zero.

## Troubleshooting

- **Launchd job didn't fire at 7am.** Check with `launchctl print gui/$UID/com.move-the-needle.morning`. If it's not listed, re-run `/needle-setup`.
- **`/needle` shows yesterday's pick at noon.** `today.md` has a 12h TTL by default (`freshness.briefing_ttl_hours` in `config.yml`). Delete `~/.claude/move-the-needle/today.md` to force a recompute, or wait for the next cron fire.
- **Engine emits `No clear pick today` every morning.** Your registry is probably stale. Run `/needle-update <slug>` on the projects you actually care about to refresh `last_check_in`.
- **Brief never reflects recent commits.** The cron invocation needs `--allowed-tools Bash` to call `git log` for momentum scoring (see refresh.sh comment). If you customized refresh.sh, restore that flag.
- **`claude -p` errors in the refresh log.** Check `~/.claude/move-the-needle/logs/refresh-<date>.log` and `launchd-stderr.log`. Most common cause: Claude Code auth expired. Run `claude` interactively to re-authenticate, then `launchctl kickstart gui/$UID/com.move-the-needle.morning` to retry.
- **`/needle-setup` aborts with "non-symlink at destination".** Something else already exists at `~/.claude/plugins/move-the-needle/`. Remove or rename it, then re-run the symlink installer.

## Uninstall

```
/needle-uninstall
```

This tears down the launchd job and removes the LaunchAgent plist. It then asks whether to delete the state directory; the default is `n` (preserve). To wipe state later:

```bash
rm -rf ~/.claude/move-the-needle/
```

The plugin source at `~/.claude/plugins/move-the-needle/` is left in place. Remove it with `/plugin remove move-the-needle` (or by deleting the symlink) when you no longer want the commands available.

## Known limitations

- macOS only in v1. The scheduler uses launchd; Linux (systemd) and Windows (Task Scheduler) are scaffolded for v2.
- No concurrency safety. The plugin assumes one machine — concurrent writes from two hosts to a synced state directory will race.
- Live signals are `git log` only. No PR status, no issue tracker, no external task systems.
- No notifications in v1. The morning refresh writes `today.md` and exits; you check `/needle` when you're ready.

See `docs/superpowers/specs/2026-05-07-move-the-needle-design.md` for design rationale.
