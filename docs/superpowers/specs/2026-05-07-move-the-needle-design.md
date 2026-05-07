# Move the Needle — Design Spec

**Date:** 2026-05-07
**Author:** Merryl D'Mello (with Claude)
**Status:** Approved for implementation
**Target:** Claude Code plugin, macOS v1, cross-platform v2

---

## 1. Motivation

Across multiple personal projects (some with collaborators, some solo, some code, some non-code), things stall. The bottleneck is not capacity — it's daily prioritization. Sitting down without a clear "what is the one thing that moves the needle today?" leaks an hour of triage and a day of momentum.

This spec defines a Claude Code plugin, **move-the-needle**, that answers that question every morning across the user's portfolio of projects, defends the recommendation transparently, and learns from disagreements when they happen.

## 2. Goals & non-goals

### Goals (in scope for v1)

- Pick **one outcome** across all active projects each day, weighted by closeness-to-shipping.
- Provide that pick automatically each morning (via macOS launchd) and on demand (`/needle`).
- Maintain a registry of project goals, outcomes, and steps that the user can hand-edit or update via conversation.
- Render every recommendation with explicit, traceable rationale — no black-box scoring.
- Allow override (`/needle-pick`) with conversational tuning that proposes (but never imposes) registry edits.
- Surface portfolio drift (when the user's overrides systematically disagree with the model) on Sundays and on demand via `/needle-status`.
- Distribute as a self-contained Claude Code plugin (macOS-only in v1; Linux + Windows scaffolded for v2).

### Non-goals (deferred or never)

- Multi-user / shared-portfolio support.
- Tag/category system across projects.
- Time tracking, hour estimates, burndown charts.
- Project dependency graphs (`blocks: [other-project]`).
- Multi-machine state sync.
- Notifications (deferred to v2; cron just writes the briefing file).
- Linux and Windows schedulers (scaffolded layout, implementation in v2).
- Integration with external systems (Linear, Notion, GitHub PRs/issues) — only `git log` is consulted in v1.
- Concurrency-safe registry edits (single-user, single-machine assumption).
- Any LLM-based learning beyond conversational override capture (no fine-tuning, no embeddings).

## 3. End-to-end user experience

### 3.1 Eight slash commands

| Command | Purpose | Typical frequency |
|---|---|---|
| `/needle` | Show today's recommendation (cache-first, falls through to live recompute) | Daily |
| `/needle-setup` | One-time interactive wizard: detect OS, pick cron time, configure projects root, install launchd plist | Once at install |
| `/needle-add` | Register a new project (code or non-code) into the registry | Whenever a new project starts |
| `/needle-update [project]` | Refresh a project's outcomes/steps/blockers via guided conversation | Weekly or as state changes |
| `/needle-pick <project>` | Override today's pick; engine asks why and proposes at most one registry diff | Whenever the model is wrong |
| `/needle-status` | Portfolio view — every active project's current outcomes, plus drift patterns from recent overrides | Weekly |
| `/needle-why` | Show all candidates with their score components (debug / trust view) | Whenever a pick feels surprising |
| `/needle-uninstall` | Remove the launchd plist and (optionally) the state directory | Once, if uninstalling |

### 3.2 Briefing format ("brief with reasoning")

```
Today: book — Book chapter 3 to editor

1 step from done; weighted 4/5; you moved on this in the last week.

Next:
  · Final read-through of section 3
  · Send PDF to editor by EOD

(runners-up: apex/OAuth flow • 0.75 — /needle-pick apex)
```

The two-to-three-sentence rationale is built deterministically from the score components that drove the pick, not freeform LLM prose. See §6.4.

### 3.3 The "no clean pick" fallback

When all candidate scores fall below `confidence_floor` (default `0.40`), or no candidates pass filtering at all, the engine refuses to recommend confidently. It produces a diagnosis and a short list of suggested moves (`/needle-update <stale-project>`, `/needle-add <new-thing>`, etc.). See §6.5.

## 4. Architecture

### 4.1 Plugin layout (`~/.claude/plugins/move-the-needle/`)

```
move-the-needle/
├── plugin.json                            # name, version, description, platforms
├── README.md                              # install + setup steps + command reference
├── commands/                              # eight thin .md dispatchers
│   ├── needle.md
│   ├── needle-setup.md
│   ├── needle-add.md
│   ├── needle-update.md
│   ├── needle-pick.md
│   ├── needle-status.md
│   ├── needle-why.md
│   └── needle-uninstall.md
├── skills/
│   └── needle-engine/
│       └── SKILL.md                       # the brain: parse, score, render, converse
└── scheduler/
    ├── macos/
    │   ├── refresh.sh                     # the cron entry (calls claude -p)
    │   └── plist.template                 # ~/Library/LaunchAgents target
    ├── linux/                             # placeholder for v2
    │   └── README-coming-soon.md
    └── windows/                           # placeholder for v2
        └── README-coming-soon.md
```

### 4.2 State directory (`~/.claude/move-the-needle/`)

Lives outside the plugin so that reinstalling/upgrading the plugin never touches the user's data.

```
~/.claude/move-the-needle/
├── config.yml                              # global config (see §4.3)
├── projects/                               # one markdown file per project
│   ├── apex.md
│   ├── book-draft.md
│   └── ...
├── today.md                                # latest briefing produced by cron or /needle
├── overrides.jsonl                         # append-only log of overrides + reasons
├── refresh.sh                              # symlink (or copy) of scheduler/macos/refresh.sh
└── logs/
    └── refresh-YYYY-MM-DD.log              # cron run logs, last 14 days
```

### 4.3 `config.yml` schema

```yaml
ranking:
  tiebreak_window: 0.10          # scores within this delta are considered tied
  momentum_bonus: 0.15           # added when project has activity in last 7 days
  deadline_window_days: 14       # outcomes closer than this get pressure
  deadline_bonus_max: 0.40       # max additive bonus for an imminent deadline
  confidence_floor: 0.40         # below this, fallback fires
  status_factor_planned: 0.7     # planned outcomes scored at 70% of in-progress
freshness:
  briefing_ttl_hours: 12         # /needle reads cached today.md within this window
  stale_check_in_days: 14        # past this, /needle nudges for /needle-update
discovery:
  projects_root: /Users/<you>/Desktop/Projects   # set by /needle-setup
schedule:
  hour: 7                        # 0–23, set by /needle-setup
  minute: 0                      # 0–59
```

All keys have defaults; the file is rewritten on every `/needle-setup` run, preserving any keys the user added by hand.

### 4.4 Separation of concerns

| Concern | Lives in |
|---|---|
| User-facing verbs (one per command) | `commands/*.md` — thin dispatchers, ~30–60 lines each |
| Reasoning, ranking, conversational tuning, registry edits | `skills/needle-engine/SKILL.md` — the engine, loaded only when needed |
| Project state, briefing cache, override log | `~/.claude/move-the-needle/` — outside the plugin, hand-editable |
| Scheduler install/uninstall | `scheduler/macos/` invoked by `/needle-setup` and `/needle-uninstall` |

The engine skill description is written so Claude auto-activates it whenever a `/needle-*` command needs reasoning beyond cache-hit display. Cache-hit `/needle` does *not* load the engine — it just reads `today.md` and prints. This keeps daily-use latency low.

## 5. Data model

### 5.1 Project file format

Path: `~/.claude/move-the-needle/projects/<slug>.md`

```yaml
---
name: APEX
slug: apex
root: /Users/<you>/Desktop/Projects/APEX     # null for non-code projects
type: code                                    # code | non-code
status: active                                # active | paused | done
weight: 3                                     # 1–5 default 3; 0 = paused, ranking ignores
north_star: "Ship B2B beta to first 10 customers by 2026-08-31"
created: 2026-05-07
last_check_in: 2026-05-07
---

## Current outcomes

- [ ] **OAuth flow live in production** (in-progress, due 2026-05-22)
  - [x] Provider integration scaffolded
  - [x] Token refresh logic
  - [ ] Error states UI
  - [ ] E2E tests on staging
  - [ ] Promote to prod

- [ ] **Pricing page copy v1** (planned)
  - [ ] Draft three tiers
  - [ ] Sarah's feedback
  - [ ] Wire to Stripe checkout

- [ ] **Onboarding emails** (blocked: legal review sent 2026-04-29)

## Blockers

- Legal review on T&Cs (sent 2026-04-29 — chase Friday)

## Notes

Anything freeform.

## Archived

- [x] **Initial provider research** (done 2026-04-15)
```

### 5.2 Outcome syntax

The engine only parses outcomes under the `## Current outcomes` heading. Items under `## Archived` are ignored for ranking purposes — they exist for the user's reference and audit trail only.

An **outcome** is recognized by the engine as:
- A list item under `## Current outcomes`
- Whose label is **bold-wrapped** (`**...**`)
- Followed by a parenthetical containing a status keyword and optional `due <ISO date>`

Status vocabulary:
- `in-progress` — actively being worked on
- `planned` — intent exists, no work yet
- `blocked: <reason>` — cannot progress; reason is captured verbatim
- `done` — shipped (typically moved to `## Archived` shortly after)

Steps under an outcome are nested checkboxes (`- [ ]` / `- [x]`). The engine counts these to compute proximity-to-done.

### 5.3 Computed fields (derived at runtime, not stored)

Per outcome:
- `steps_total` = total checkbox count under this outcome
- `steps_done` = checked checkbox count
- `steps_remaining` = `steps_total - steps_done`
- `progress_ratio` = `steps_done / max(steps_total, 1)`
- `momentum` = boolean (see §6.2)

Per project:
- `last_signal` = most recent commit timestamp from `git log --since=7.days` (code projects only)
- `staleness_days` = days since `max(last_check_in, last_signal)`

### 5.4 Override log (`overrides.jsonl`)

Append-only, one JSON object per line:

```json
{"date":"2026-05-07","picked_by_skill":"book/chapter-3-to-editor","overrode_to":"apex/oauth-flow-live-in-production","reason":"Investor demo Friday","edits_applied":[{"file":"apex.md","change":"oauth-flow.due: null → 2026-05-09"}]}
```

Used by drift detection (§7.3) and by `/needle-why` for retrospective context.

## 6. Ranking algorithm

### 6.1 Filter (Step 1)

For each project, build a candidate list of outcomes meeting **all** of:
- `project.status == active`
- `project.weight > 0`
- `outcome.status ∈ {in-progress, planned}`
- Outcome has at least one checkbox step OR a `due` date

If the candidate list is empty after filtering, fall through to §6.5.

### 6.2 Score formula (Step 2)

For each candidate outcome:

```
shipping_proximity = steps_done / max(steps_total, 1)
weight_factor      = weight / 3
status_factor      = 1.0 if in-progress else 0.7
momentum_bonus     = 0.15 if has_recent_activity else 0

if due:
  raw_pressure   = (deadline_window_days - days_until_due) / deadline_window_days
  pressure       = min(1.0, max(0, raw_pressure))     # clamp to [0, 1]; overdue caps at 1
  deadline_bonus = pressure * deadline_bonus_max
else:
  deadline_bonus = 0

score = shipping_proximity * weight_factor * status_factor
        + momentum_bonus
        + deadline_bonus
```

**Note on score scale.** `score` is a raw, unbounded number — not a normalized 0–1 confidence. With `weight=5`, full proximity, both bonuses, and `deadline_bonus_max=0.40`, the maximum possible score is `(1.0 × 5/3 × 1.0) + 0.15 + 0.40 = 2.22`. The `confidence_floor` (default `0.40`) in §6.5 is a raw-score cutoff on this same scale, intentionally — implementers should not normalize.

**Note on overdue outcomes.** Clamping `pressure` to a max of `1.0` means an outcome 0 days from due gets the full `deadline_bonus_max`, and so does an outcome 30 days overdue — the bonus does not escalate beyond the configured max. Severely overdue items still surface via momentum and proximity; the deadline bonus alone shouldn't override an outcome that's structurally further from done.

`has_recent_activity`:
- **Code project**: `git log --since=7.days` returns ≥1 commit in `project.root`
- **Non-code project**: `last_check_in` is within the past 7 days

### 6.3 Tiebreak (Step 3)

When the top two scores are within `tiebreak_window` (default `0.10`):
1. Prefer the outcome with **fewer absolute `steps_remaining`**.
2. Else, prefer the project with more recent activity (`last_signal` for code, `last_check_in` for non-code).
3. Else, prefer the outcome whose project has a closer `due` (or any `due` at all).
4. Else, alphabetical by project slug — fully deterministic.

### 6.4 Render (Step 4)

The engine emits an internal JSON object:

```json
{
  "winner": {
    "project": "book",
    "outcome": "Book chapter 3 to editor",
    "score": 1.21,
    "steps_remaining": 1,
    "rationale_components": ["near_done", "high_weight", "recent_activity"]
  },
  "runners_up": [{"project": "apex", "outcome": "OAuth flow live", "score": 0.75}],
  "next_actions": ["Final read-through of section 3", "Send PDF to editor by EOD"]
}
```

Each `rationale_component` flag has a fixed sentence template:
- `near_done` → "1 step from done" (or "N steps from done")
- `high_weight` → "weighted N/5"
- `recent_activity` → "you moved on this in the last week"
- `imminent_deadline` → "due in N days"
- `back_burner_low_weight` → (only used in fallback diagnostics)

The two-to-three-sentence rationale is the joined templates. `next_actions` are the first 1–2 unchecked checkboxes under the winning outcome.

### 6.5 "No clean pick" fallback (Step 5)

Triggered when:
- Filter (§6.1) returns zero candidates, OR
- Top score < `confidence_floor` (default `0.40`)

Output template:

```
No clear pick today. Here's why:
  · <count> projects active, <count> outcomes in-progress
  · <project> last touched <N>d ago — registry probably stale
  · <count> outcomes blocked

Suggested moves (pick one):
  · /needle-update <stalest-project>
  · /needle-pick <project> — work on it anyway, you'll figure out what
  · /needle-add <name>     — add a new outcome you actually want to ship
```

### 6.6 Tunable knobs

All thresholds in §6.2–§6.5 live in `config.yml` (see §4.3). The engine reads them on every run; users can A/B-tune by editing the file.

## 7. Conversational flows

Two entry points share one conversation primitive: **propose-diff, confirm, apply**.

### 7.1 `/needle-update [project]`

1. If no project arg: pick the project with highest `staleness_days` where `weight > 0`.
2. Read the project file. Summarize current outcomes.
3. Ask "What's changed since `last_check_in`?"
4. Parse the user's response. Match against allowed edit patterns (§7.4).
5. Show the proposed diff. Ask `(y/edit/n)`.
6. On `y`: apply edit, update `last_check_in` to today, write the file.
7. Cap: **at most one diff per conversation.** If the user describes more, route them to a follow-up `/needle-update` call.

### 7.2 `/needle-pick <project>`

1. If `<project>` doesn't exist: fuzzy-match against registered projects, suggest the closest, exit.
2. Set today's pick to `<project>` immediately (write `today.md`, append to `overrides.jsonl`).
3. Ask "What makes `<project>` the better call right now?"
4. If user passes `--silent` or doesn't engage: log the override fact + empty reason, exit.
5. Otherwise: parse reason against §7.4 patterns; propose at most one diff; confirm; apply.

### 7.3 Drift detection

On Sundays (or first `/needle` call after Sunday 00:00 local), if `overrides.jsonl` shows ≥3 overrides in the last 7 days against the same losing project, append one line to the briefing:

```
(7-day pattern: book recommended 5x, picked 1x. Want to revisit weights? /needle-update book)
```

`/needle-status` always shows drift patterns when present, regardless of day.

### 7.4 Allowed edit patterns

The engine recognizes a bounded set of edits, never more than one per conversation:

| Reason pattern | Proposed edit |
|---|---|
| "X is more urgent" / "demo Friday" / explicit date | Add or update `due` on outcome |
| "Y is no longer important" / "back-burner Y" | Decrease project `weight` (with new value shown) |
| "X is actually blocked" / "waiting on Z" | Outcome status → `blocked: <reason>` |
| "I finished X" / "X shipped" | Outcome status → `done` (and move to `## Archived`) |
| "Z isn't a real outcome anymore" | Outcome moved to `## Archived` |
| "Your data on Y is stale" / "haven't touched Y in weeks" | No edit. Recommend `/needle-update Y`. |
| Vague / unmatched | No edit. Log override fact + reason verbatim. |

### 7.5 Hard guardrails

In this section, **"registry file"** means a project file at `~/.claude/move-the-needle/projects/*.md`. State files like `today.md` and `overrides.jsonl` are *not* registry files — the engine writes those freely as part of normal operation (cron writes `today.md`, `/needle-pick` appends to `overrides.jsonl` before any conversation begins).

The engine never:
- Edits a registry file without explicit user `y` confirmation.
- Decreases a weight to 0 (pause is `/needle-update` territory only).
- Marks an outcome `done` without the user saying so in plain language.
- Deletes anything — `## Archived` is the lowest-floor move.

## 8. Cron + caching contract

### 8.1 macOS scheduler (v1)

Installed by `/needle-setup` at `~/Library/LaunchAgents/com.move-the-needle.morning.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.move-the-needle.morning</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/env</string>
    <string>bash</string>
    <string>{{HOME}}/.claude/move-the-needle/refresh.sh</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key><integer>{{SCHEDULE_HOUR}}</integer>
    <key>Minute</key><integer>{{SCHEDULE_MINUTE}}</integer>
  </dict>
  <key>StandardOutPath</key>
  <string>{{HOME}}/.claude/move-the-needle/logs/launchd-stdout.log</string>
  <key>StandardErrorPath</key>
  <string>{{HOME}}/.claude/move-the-needle/logs/launchd-stderr.log</string>
</dict>
</plist>
```

Loaded with `launchctl bootstrap gui/$UID <plist>`. Removed with `launchctl bootout gui/$UID/com.move-the-needle.morning`.

### 8.2 `refresh.sh` contract

```bash
#!/usr/bin/env bash
set -euo pipefail
STATE="$HOME/.claude/move-the-needle"

# No-op if registry is empty
[ -d "$STATE/projects" ] && [ -n "$(ls -A "$STATE/projects" 2>/dev/null)" ] || exit 0

mkdir -p "$STATE/logs"

# Compute fresh briefing in non-interactive Claude
claude -p "Run move-the-needle engine non-interactively. Read state from $STATE,
projects from config.yml. Compute today's pick using the ranking algorithm in
needle-engine SKILL.md. Render the brief-with-reasoning format. Write the result
to $STATE/today.md (overwrite). Read-only on the registry — do not modify any
project files. Output one line of confirmation." \
  > "$STATE/logs/refresh-$(date +%F).log" 2>&1
```

### 8.3 Read-only-during-cron contract

The engine, when invoked non-interactively (i.e. by `refresh.sh`), **must not** modify any file in `~/.claude/move-the-needle/projects/` or `overrides.jsonl`. It only writes `today.md` and the log. All registry edits go through interactive commands (`/needle-update`, `/needle-pick`).

Rationale: a cron that can edit user data while the user sleeps is a cron that can corrupt user data while the user sleeps. Strict read-only at cron-time means every state change has a human in the loop.

### 8.4 `today.md` schema

Every `today.md` written by the engine (whether from cron or from a live `/needle`) starts with this exact two-line header:

```markdown
# Move the Needle — YYYY-MM-DD

**Today: <project-slug> — <outcome-title>**

...rest of brief-with-reasoning...
```

The first heading line is canonical for cache freshness checks — the date is parsed from `# Move the Needle — `. Any other content before that line is treated as a corrupt cache and triggers recompute.

### 8.5 Cache logic in `/needle`

```
1. If ~/.claude/move-the-needle/today.md exists:
   a. Read the first non-empty line.
   b. If it matches `# Move the Needle — YYYY-MM-DD`, parse the date.
   c. If header date == today AND file mtime within briefing_ttl_hours:
      → display the cached file. Exit.
2. Otherwise (no file, malformed header, stale date, or mtime past TTL):
   a. Invoke the needle-engine skill.
   b. Engine computes live, renders the brief, writes today.md.
   c. Display the result.
```

Cache invalidation: `/needle-update` and `/needle-pick`, on successful completion, delete `today.md`. The next `/needle` is forced live.

### 8.6 Missed runs

If the laptop is closed at the scheduled time, launchd does **not** retry — the morning briefing is simply absent. `/needle` recomputes live when next invoked. (Linux v2 will use `Persistent=true` on systemd timers to retry missed runs; Windows v2 will use Task Scheduler's start-on-wake option.)

## 9. Error handling

Failure modes, in priority order:

### 9.1 Setup hasn't been run (no `config.yml`)
- **User sees**: `"move-the-needle isn't set up yet. Run /needle-setup."`
- **System**: every command except `/needle-setup` checks for `config.yml` first; missing → exit cleanly.

### 9.2 Registry is empty
- **User sees**: `"No projects registered yet. Run /needle-add <path-or-name>."`
- **System**: exit 0, no error log.

### 9.3 Project file has malformed YAML frontmatter
- **User sees** (in briefing): `"[!] apex.md: invalid frontmatter — skipping for today's pick. Fix the file or run /needle-update apex."`
- **System**: engine catches the parse error, includes the project in the rendered brief's "errors" list, continues scoring other projects.

### 9.4 Project `root` path no longer exists
- **User sees**: `"[!] apex: root path /Users/.../APEX no longer exists. Treating as non-code (no git signals). Run /needle-update apex to fix."`
- **System**: sets `momentum = false` for that project, continues.

### 9.5 `git log` fails (not a repo, permissions)
- Same treatment as §9.4. Absence of the momentum signal is non-fatal.

### 9.6 `claude -p` fails during cron
- **User sees the next morning**: no `today.md` was updated; `/needle` falls through to live recompute and works normally.
- **System**: error logged. `/needle-status` shows a one-line warning if the most recent log indicates failure.

### 9.7 Cached `today.md` is stale (date mismatch)
- **User sees**: silent recompute, ~1–3s latency.
- **System**: cache invalidated, fresh computation runs.

### 9.8 `/needle-pick` on a non-existent project
- **User sees**: fuzzy-match suggestion: `"No project named 'sparkle'. Did you mean 'apex'? Registered projects: apex, book, vidya."`
- **System**: simple Levenshtein match; suggest top candidate.

### 9.9 All projects paused or all outcomes blocked/done
- **User sees**: the §6.5 "no clean pick" fallback.
- **System**: by design, not an error.

### 9.10 Concurrent `/needle-update` calls
- **System**: v1 doesn't lock files. Last-write-wins. Documented as a known limitation in README.

## 10. Testing

### 10.1 Behavioral fixtures (primary surface)

A `tests/fixtures/` directory containing state-directory snapshots. Each fixture exercises one scenario:

```
tests/
├── fixtures/
│   ├── empty/                           # no projects
│   ├── single-clear-winner/             # one obvious pick
│   ├── tied-scores/                     # tiebreak rules exercised
│   ├── all-blocked/                     # fallback case
│   ├── stale-project/                   # staleness affects scoring
│   ├── drift-pattern/                   # 5/7 overrides against same project
│   ├── malformed-yaml/                  # error handling
│   └── mixed-code-and-non-code/         # both project types ranked together
└── SMOKE.md                             # manual smoke test checklist
```

Test procedure: point `STATE` env var at a fixture directory, run `claude -p "<engine prompt>"`, eyeball the rendered output against an expected output stored alongside the fixture as `expected.md`. Discrepancies trigger a SKILL.md revision.

### 10.2 Manual smoke checklist (`tests/SMOKE.md`)

Run before each release:

```
[ ] /needle-setup on a fresh Mac → plist installed at ~/Library/LaunchAgents/com.move-the-needle.morning.plist
[ ] /needle-setup re-run → idempotent, no duplicate plist
[ ] /needle-add <new-project> → creates <slug>.md with prompted fields
[ ] /needle on empty registry → "no projects registered" message
[ ] /needle on single-project registry → renders brief with rationale
[ ] /needle-pick <non-existent> → fuzzy-match suggestion
[ ] /needle-pick <existing> + reason "demo Friday" → proposes deadline edit
[ ] /needle-update apex → reads, prompts, applies one diff
[ ] /needle-update apex → declining the diff applies nothing
[ ] /needle-status → portfolio + drift line if applicable
[ ] /needle-why → all candidates with scores
[ ] /needle-uninstall → plist removed via launchctl bootout, state directory survives by default
[ ] launchctl print gui/$UID/com.move-the-needle.morning shows the job
[ ] launchctl kickstart gui/$UID/com.move-the-needle.morning → today.md updated
[ ] simulate cron failure (revoke claude auth temporarily) → log captures the error, /needle falls through to live
```

### 10.3 No CI in v1

CI is added when Linux/Windows ship — at that point GitHub Actions runs each platform's setup non-interactively. v1 testing is the user (Merryl) running through the smoke checklist on his Mac.

## 11. Distribution

### 11.1 `plugin.json`

```json
{
  "name": "move-the-needle",
  "version": "0.1.0",
  "description": "Identifies the one outcome across all your projects that moves the needle most today. Provides /needle, /needle-add, /needle-update, /needle-pick, /needle-status, /needle-why, /needle-setup, and /needle-uninstall. Ranks outcomes by closeness to shipping with momentum and deadline bonuses. macOS only in v1.",
  "platforms": ["darwin"]
}
```

### 11.2 README structure

```
# Move the Needle

## What it does
   (One paragraph: portfolio prioritizer that picks one outcome per day.)

## Prereqs
   - macOS (Linux/Windows in v2)
   - Claude Code CLI (`claude` on PATH)

## Install
   1. Drop the plugin into ~/.claude/plugins/move-the-needle/
   2. Run /needle-setup
   3. Run /needle-add <your-first-project>
   4. Run /needle

## First-run walkthrough
   (Example session showing setup → add → first /needle.)

## Commands
   (One-line reference for each of the eight.)

## File locations
   - Plugin: ~/.claude/plugins/move-the-needle/
   - State: ~/.claude/move-the-needle/
   - LaunchAgent: ~/Library/LaunchAgents/com.move-the-needle.morning.plist

## Uninstall
   Run /needle-uninstall. Optionally: rm -rf ~/.claude/move-the-needle/

## Known limitations
   - macOS only in v1
   - No concurrency safety (single-machine assumption)
   - Live signals are git log only — no PRs, issues, or external task systems
   - Notifications dropped from v1
```

## 12. Future work (explicit non-goals for v1, candidates for later)

- **v2 — Linux scheduler** via systemd user timers (`Persistent=true` for missed runs).
- **v2 — Windows scheduler** via Task Scheduler / `schtasks`.
- **v2 — Optional notifications** (osascript on Mac, notify-send on Linux, BurntToast on Windows).
- **v3 — Richer signals**: GitHub PR/issue state via `gh`; modified-file timestamps as a momentum signal.
- **v3 — Tag/category facets** (`/needle --client work` style filters).
- **v3 — Multi-machine sync** via a private git repo for the state directory.
- **v3 — External system integrations**: Linear, Notion, GitHub Projects via MCP.

## 13. Open questions (none currently)

All design decisions have been resolved in the brainstorming phase. This section exists to capture issues found during implementation.

---

**End of spec.**
