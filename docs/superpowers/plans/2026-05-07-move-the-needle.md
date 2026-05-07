# Move the Needle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the `move-the-needle` Claude Code plugin defined in `docs/superpowers/specs/2026-05-07-move-the-needle-design.md` — a portfolio prioritizer that picks one outcome across all active projects each day, weighted by closeness-to-shipping.

**Architecture:** Eight thin slash commands dispatch to a single `needle-engine` skill that holds all reasoning. Project state lives as hand-editable markdown in `~/.claude/move-the-needle/projects/*.md`. A macOS launchd job runs `refresh.sh` each morning, which invokes `claude -p` to compute and cache today's brief. All ranking math lives as instructions in `SKILL.md` (no helper code) — verified against fixtures.

**Tech Stack:** Markdown (commands, skill, project files), bash (`refresh.sh`, launchd `bootstrap`), `git log` for live signals, Claude Code CLI (`claude -p`) as the runtime.

---

## File structure

All paths relative to repo root: `/Users/merryldmello/Desktop/Projects/OneThingThatMovesTheNeedle/`.

```
plugin/                                              # plugin source — symlinked into ~/.claude/plugins/
├── plugin.json                                       # manifest
├── README.md                                         # install + commands reference
├── commands/                                         # 8 thin command dispatchers
│   ├── needle.md
│   ├── needle-setup.md
│   ├── needle-add.md
│   ├── needle-update.md
│   ├── needle-pick.md
│   ├── needle-status.md
│   ├── needle-why.md
│   └── needle-uninstall.md
├── skills/needle-engine/SKILL.md                     # the brain
└── scheduler/
    ├── macos/refresh.sh
    ├── macos/plist.template
    ├── linux/README-coming-soon.md                   # placeholder for v2
    └── windows/README-coming-soon.md                 # placeholder for v2

tests/
├── fixtures/                                         # state-dir snapshots for behavioral tests
│   ├── empty/
│   ├── single-clear-winner/
│   ├── tied-scores/
│   ├── all-blocked/
│   ├── stale-project/
│   ├── drift-pattern/
│   ├── malformed-yaml/
│   └── mixed-code-and-non-code/
└── SMOKE.md                                          # manual smoke checklist

scripts/
├── install-symlink.sh                                # links plugin/ into ~/.claude/plugins/move-the-needle
└── run-fixture.sh                                    # runs `claude -p` against a fixture, captures output
```

State directory created by `/needle-setup` (NOT under git):
```
~/.claude/move-the-needle/
├── config.yml
├── projects/
├── today.md
├── overrides.jsonl
├── refresh.sh                                        # copy of plugin/scheduler/macos/refresh.sh
└── logs/
```

Out of repo: `~/Library/LaunchAgents/com.move-the-needle.morning.plist` (installed by `/needle-setup`, removed by `/needle-uninstall`).

## Conventions

**Branching.** Work on `main` directly — solo project, no parallel work expected. If a task fails, revert with `git revert <sha>` rather than amending.

**Commit style.** Imperative subject, body explains why if non-obvious. Co-author trailer per repo norms.

**Markdown fencing convention.** Many task steps show SKILL.md content inside a markdown code fence in the plan. Where that inner content itself contains a code fence (e.g. an output template the engine should emit), use **quadruple-backticks** for the outer plan fence so the inner triple-backticks survive. When pasting into the actual `SKILL.md` file, drop the outer fence and keep the inner triple-backticks.

**Test loop for SKILL.md changes.** Traditional TDD doesn't fit when the "implementation" is markdown instructions executed by an LLM. The fixture-driven loop:
1. Add or update a fixture in `tests/fixtures/<scenario>/state/` (state directory) and `tests/fixtures/<scenario>/expected.md` (expected brief).
2. Edit `SKILL.md` to handle the scenario.
3. Run `bash scripts/run-fixture.sh <scenario>` — invokes `claude -p` against the fixture, writes actual output to `tests/fixtures/<scenario>/actual.md`.
4. `diff tests/fixtures/<scenario>/expected.md tests/fixtures/<scenario>/actual.md` — eyeball discrepancies, accept LLM-reasonable variance in prose, fail on factual differences (wrong outcome chosen, score off by >0.05, missing rationale flag).
5. Commit when satisfied.

**Plugin install during dev.** A symlink `~/.claude/plugins/move-the-needle` → `<repo>/plugin` so edits propagate without reinstall. Established once in Task 1.

---

## Phase 1 — Plugin scaffold and the empty-registry path

### Task 1: Repo and plugin scaffold

**Files:**
- Create: `plugin/plugin.json`
- Create: `plugin/README.md` (skeleton — filled in Task 28)
- Create: `plugin/commands/.gitkeep`, `plugin/skills/needle-engine/.gitkeep`, `plugin/scheduler/macos/.gitkeep`, `plugin/scheduler/linux/.gitkeep`, `plugin/scheduler/windows/.gitkeep`
- Create: `tests/fixtures/.gitkeep`, `tests/SMOKE.md` (skeleton)
- Create: `scripts/install-symlink.sh`
- Create: `.gitignore`

- [ ] **Step 1.1: Create `.gitignore`**

```gitignore
.DS_Store
tests/fixtures/*/actual.md
*.log
```

- [ ] **Step 1.2: Create `plugin/plugin.json`**

```json
{
  "name": "move-the-needle",
  "version": "0.1.0",
  "description": "Identifies the one outcome across all your projects that moves the needle most today. Provides /needle, /needle-add, /needle-update, /needle-pick, /needle-status, /needle-why, /needle-setup, and /needle-uninstall. Ranks outcomes by closeness to shipping with momentum and deadline bonuses. macOS only in v1.",
  "platforms": ["darwin"]
}
```

- [ ] **Step 1.3: Create `plugin/README.md` skeleton**

Just the title and a "see docs/superpowers/specs/" pointer for now — full README is Task 28.

```markdown
# Move the Needle

Portfolio prioritizer for Claude Code. Picks the one outcome across all your projects that moves the needle most each day.

See `docs/superpowers/specs/2026-05-07-move-the-needle-design.md` for the design spec.

(Full README arrives in Task 28.)
```

- [ ] **Step 1.4: Create the directory tree with `.gitkeep` placeholders**

```bash
mkdir -p plugin/commands plugin/skills/needle-engine plugin/scheduler/macos plugin/scheduler/linux plugin/scheduler/windows tests/fixtures scripts
touch plugin/commands/.gitkeep plugin/skills/needle-engine/.gitkeep plugin/scheduler/macos/.gitkeep plugin/scheduler/linux/.gitkeep plugin/scheduler/windows/.gitkeep tests/fixtures/.gitkeep
```

- [ ] **Step 1.5: Create `tests/SMOKE.md` skeleton**

Copy the 15-line `[ ]` checklist from spec §10.2 verbatim into `tests/SMOKE.md`. We'll tick items off as commands ship.

- [ ] **Step 1.6: Create `scripts/install-symlink.sh`**

```bash
#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_SRC="$REPO_ROOT/plugin"
PLUGIN_DEST="$HOME/.claude/plugins/move-the-needle"

if [ -e "$PLUGIN_DEST" ] && [ ! -L "$PLUGIN_DEST" ]; then
  echo "Refusing to overwrite non-symlink at $PLUGIN_DEST" >&2
  exit 1
fi

mkdir -p "$HOME/.claude/plugins"
ln -sfn "$PLUGIN_SRC" "$PLUGIN_DEST"
echo "Symlink: $PLUGIN_DEST -> $PLUGIN_SRC"
```

- [ ] **Step 1.7: Make script executable and run it**

```bash
chmod +x scripts/install-symlink.sh
bash scripts/install-symlink.sh
ls -la ~/.claude/plugins/move-the-needle
```

Expected: a symlink pointing at `<repo>/plugin`.

- [ ] **Step 1.8: Verify the plugin appears in Claude Code**

Reload Claude Code (or run `/plugin list` if available — check using `@plugin-dev:plugin-structure` skill if uncertain). The plugin should be listed but have no commands yet (commands directory is empty besides `.gitkeep`).

- [ ] **Step 1.9: Commit**

```bash
git add .gitignore plugin/ tests/ scripts/
git commit -m "scaffold plugin directory tree and dev symlink"
```

---

### Task 2: Engine skill skeleton + empty-registry behavior

**Files:**
- Create: `plugin/skills/needle-engine/SKILL.md`
- Create: `plugin/commands/needle.md`
- Create: `tests/fixtures/empty/state/` (empty directory tree representing "no projects")
- Create: `tests/fixtures/empty/expected.md`
- Create: `scripts/run-fixture.sh`

- [ ] **Step 2.1: Write fixture `tests/fixtures/empty/state/config.yml`**

Use the default `config.yml` from spec §4.3, with `projects_root` set to a placeholder path that doesn't exist (`/tmp/no-such-projects`).

- [ ] **Step 2.2: Write `tests/fixtures/empty/expected.md`**

```markdown
# Move the Needle — 2026-05-07

No projects registered yet. Run `/needle-add <path-or-name>` to add your first project.
```

(Date will vary per run — the fixture runner accepts current-date in the header line.)

- [ ] **Step 2.3: Write `scripts/run-fixture.sh`**

```bash
#!/usr/bin/env bash
set -euo pipefail
FIXTURE="$1"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export STATE="$REPO_ROOT/tests/fixtures/$FIXTURE/state"

if [ ! -d "$STATE" ]; then
  echo "Fixture not found: $STATE" >&2
  exit 1
fi

# Both env var (STATE) and inline path are passed — engine honors STATE if set; the
# inline path is a belt-and-suspenders for prompts where env-var resolution drifts.
claude -p "Run move-the-needle engine non-interactively. STATE=$STATE. Read state from \$STATE, projects from config.yml in that directory. Compute today's pick using the ranking algorithm in needle-engine SKILL.md. Render the brief-with-reasoning format. Write the result to stdout. Read-only on the registry — do not modify any project files." \
  > "$REPO_ROOT/tests/fixtures/$FIXTURE/actual.md"

# Strip the date header from both before diffing so today's date doesn't cause spurious failures.
strip_date() { sed -E 's/^# Move the Needle — [0-9]{4}-[0-9]{2}-[0-9]{2}/# Move the Needle — DATE/' "$1"; }

echo "--- diff (expected vs actual, dates normalized) ---"
diff -u <(strip_date "$REPO_ROOT/tests/fixtures/$FIXTURE/expected.md") <(strip_date "$REPO_ROOT/tests/fixtures/$FIXTURE/actual.md") || true
```

```bash
chmod +x scripts/run-fixture.sh
```

- [ ] **Step 2.4: Write minimal `plugin/skills/needle-engine/SKILL.md`**

YAML frontmatter + a short body that handles only the empty-registry case. The description must be specific enough that Claude auto-activates it for needle commands.

```markdown
---
name: needle-engine
description: Computes the daily move-the-needle pick — reads project registry at <state>/projects/, applies the ranking algorithm from the move-the-needle spec (closeness-to-shipping × weight × status + momentum + deadline bonuses), and renders a brief-with-reasoning. Activates whenever a /needle, /needle-add, /needle-update, /needle-pick, /needle-status, or /needle-why command needs reasoning beyond a cache hit. Reads state from $HOME/.claude/move-the-needle/ unless STATE env var overrides.
---

# Needle engine

You are the reasoning core of the `move-the-needle` plugin. Your job is to read the project registry, compute the daily pick, and render the brief-with-reasoning.

## Inputs

- State directory: `$HOME/.claude/move-the-needle/` by default; honor `STATE` env var if set.
- Config file: `<state>/config.yml`.
- Project files: `<state>/projects/*.md`.

## Empty registry

If `<state>/projects/` does not exist, is empty, or contains no files matching `*.md`, output:

```
# Move the Needle — <today's date in YYYY-MM-DD>

No projects registered yet. Run `/needle-add <path-or-name>` to add your first project.
```

(...full ranking + rendering instructions arrive in Tasks 6–9.)
```

- [ ] **Step 2.5: Write `plugin/commands/needle.md`**

For now this is the bare minimum that delegates everything to the engine — cache logic comes in Task 11.

```markdown
---
name: needle
description: Show today's move-the-needle pick. Reads cached today.md if fresh; otherwise computes live via the needle-engine skill.
---

Read `$HOME/.claude/move-the-needle/today.md` if it exists. If it has a header line of the form `# Move the Needle — YYYY-MM-DD` matching today's date, and the file's mtime is within 12 hours, display the contents and exit.

Otherwise, invoke the needle-engine skill to compute today's pick and write the result to `$HOME/.claude/move-the-needle/today.md`. Then display.
```

- [ ] **Step 2.6: Run the empty fixture**

```bash
bash scripts/run-fixture.sh empty
```

Expected: actual.md matches expected.md (modulo today's date in the header). Eyeball the diff.

- [ ] **Step 2.7: Commit**

```bash
git add plugin/ tests/ scripts/run-fixture.sh
git commit -m "engine skeleton — handles empty registry"
```

---

## Phase 2 — Project registration and the single-project happy path

### Task 3: Project file format + `/needle-add` (interactive)

**Files:**
- Create: `plugin/commands/needle-add.md`
- Create: `tests/fixtures/single-clear-winner/state/config.yml`
- Create: `tests/fixtures/single-clear-winner/state/projects/apex.md` (sample)

- [ ] **Step 3.1: Write `tests/fixtures/single-clear-winner/state/projects/apex.md`**

Use the example from spec §5.1 verbatim — APEX project with three outcomes (OAuth flow at 3/5 in-progress, pricing page planned at 0/3, onboarding emails blocked).

- [ ] **Step 3.2: Write `tests/fixtures/single-clear-winner/state/config.yml`**

Standard defaults from spec §4.3, `projects_root: /tmp/test-projects`.

- [ ] **Step 3.3: Write `plugin/commands/needle-add.md`**

This command is interactive — gathers fields by asking the user, then writes a project file. Spec §3.1.

```markdown
---
name: needle-add
description: Register a new project (code or non-code) into the move-the-needle registry. Interactive — prompts for name, root path (or null for non-code), north-star, weight, and first 1–3 outcomes. Writes a new file under $HOME/.claude/move-the-needle/projects/<slug>.md.
---

Guide the user through registering a project:

1. Ask for the project **name** (display name, e.g. "APEX" or "Book draft"). Derive a `slug` (lowercase, hyphens, no special chars) and confirm.
2. Ask whether the project is **code or non-code**.
3. If code: ask for the **root path** (absolute filesystem path to the project's git repo). Verify it exists and is a git repository (`git -C <path> rev-parse`). If not, warn and ask again.
4. If non-code: set `root: null`, `type: non-code`.
5. Ask for the **north-star** — one sentence describing what success looks like.
6. Ask for the **weight** (1–5, default 3). Explain: "1 = back-burner, 5 = top priority."
7. Ask whether to add an **initial outcome**. If yes, prompt for outcome title, status (in-progress/planned), optional due date, and 1–5 step descriptions (one per line).
8. After all fields are gathered, write the file to `$HOME/.claude/move-the-needle/projects/<slug>.md` using the format in spec §5.1.
9. Confirm: `Registered <name> (<slug>). Run /needle to see today's pick.`

Do not overwrite an existing `<slug>.md` — if one exists, ask the user to choose a different name or run `/needle-update <slug>` instead.
```

- [ ] **Step 3.4: Run the single-clear-winner fixture (preview only — engine doesn't yet rank)**

```bash
bash scripts/run-fixture.sh single-clear-winner
```

Expected: engine still hits the empty-registry path because we haven't added ranking logic. That's fine — we're staging the fixture for Task 6.

- [ ] **Step 3.5: Commit**

```bash
git add plugin/commands/needle-add.md tests/fixtures/single-clear-winner/
git commit -m "add /needle-add command and single-clear-winner fixture"
```

---

### Task 4: Engine — parse project files

**Files:**
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 4.1: Add the "Parse projects" section to SKILL.md**

After the "Empty registry" section, add:

````markdown
## Parse the registry

For each `*.md` file in `<state>/projects/`:

1. Read the file. Split YAML frontmatter (between `---` fences at the top) from the body.
2. Parse frontmatter. Required fields: `name`, `slug`, `type`, `status`, `weight`, `north_star`, `created`, `last_check_in`. Optional: `root` (must be present for `type: code`).
3. **If frontmatter is malformed** (missing required field, invalid YAML), skip this project, accumulate the error in a per-run `errors` list to surface in the rendered brief.
4. Locate the `## Current outcomes` heading in the body. Items under `## Archived` are ignored.
5. Each outcome is a top-level list item under `## Current outcomes` matching this shape:
   ```
   - [ ] **<title>** (<status-keyword>[, due <ISO-date>])
     - [ ] <step>
     - [x] <step>
     ...
   ```
   - `<status-keyword>`: `in-progress`, `planned`, `blocked: <reason>`, or `done`.
   - Steps: nested checkboxes immediately under the outcome line.
6. For each outcome, compute:
   - `steps_total` = count of nested checkboxes
   - `steps_done` = count of nested checkboxes that are `[x]`
   - `steps_remaining` = `steps_total - steps_done`

Output the parsed registry as an internal JSON-shaped data structure (you can keep this in your reasoning context — no need to write to disk).
````

- [ ] **Step 4.2: Run a one-off `claude -p` call asking the engine to dump what it parsed**

We're not yet rendering a brief; we just want to verify the engine recognizes the three outcomes. Run (do NOT edit `run-fixture.sh` for this — keep it stable):

```bash
STATE="$(pwd)/tests/fixtures/single-clear-winner/state" \
  claude -p "Activate the needle-engine skill. STATE=$STATE. Parse the registry at \$STATE/projects/. Report what you found: project count, each project's name and slug, each outcome's title, status, and steps_done/total. Do NOT pick or render — just report parsing."
```

Confirm output identifies APEX with 3 outcomes (OAuth flow at 3/5 in-progress, pricing page at 0/3 planned, onboarding emails blocked).

- [ ] **Step 4.3: Commit**

```bash
git add plugin/skills/needle-engine/SKILL.md
git commit -m "engine: parse project files and outcomes"
```

---

### Task 5: Engine — score formula (no momentum or deadline yet)

**Files:**
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 5.1: Add "Score outcomes" section to SKILL.md**

```markdown
## Score outcomes

For each project, build a candidate list. An outcome is a **candidate** only if all are true:
- `project.status == "active"`
- `project.weight > 0`
- `outcome.status ∈ {in-progress, planned}`
- Outcome has at least one checkbox step OR a `due` date

For each candidate, compute:

```
shipping_proximity = steps_done / max(steps_total, 1)
weight_factor      = weight / 3
status_factor      = 1.0 if status == "in-progress" else 0.7

score = shipping_proximity * weight_factor * status_factor
```

**Score is unbounded — do not normalize.** With `weight=5`, full proximity, both bonuses (added later), and `deadline_bonus_max=0.40`, the maximum possible score is approximately 2.22. The `confidence_floor` (used by the fallback path) is a raw cutoff on this same scale.

(Momentum and deadline bonuses arrive in Tasks 7–8. For now, set both to 0.)

Pick the candidate with the highest `score`. If multiple are tied within `tiebreak_window` (from config), defer to Task 6's tiebreak logic — for now, pick alphabetically by project slug.

If the candidate list is empty after filtering, fall through to the "No clean pick" output (Task 9).
```

- [ ] **Step 5.2: Add "Render the brief" stub**

```markdown
## Render the brief

Output to stdout:

```
# Move the Needle — <YYYY-MM-DD today>

**Today: <project-slug> — <outcome-title>**

<rationale: 2–3 sentences from rationale_components, see Task 7.>

Next:
  · <first unchecked step>
  · <second unchecked step (if exists)>
```

(Full rationale + runners-up format arrives in Tasks 7–8.)
```

- [ ] **Step 5.3: Update `tests/fixtures/single-clear-winner/expected.md`**

Compute the expected pick by hand. With APEX/OAuth flow at 3/5, weight 3, in-progress, no momentum yet, no deadline yet:
`score = (3/5) × (3/3) × 1.0 = 0.60`. The other two candidates are pricing page (planned, 0/3 → 0) and onboarding emails (blocked, filtered out). Winner: OAuth flow.

```markdown
# Move the Needle — <YYYY-MM-DD>

**Today: apex — OAuth flow live in production**

3 of 5 steps done; weighted 3/5.

Next:
  · Error states UI
  · E2E tests on staging
```

- [ ] **Step 5.4: Run the fixture**

```bash
bash scripts/run-fixture.sh single-clear-winner
```

Expected: actual.md matches expected.md within reasonable LLM prose variance. Outcome must be APEX/OAuth flow. Score must be 0.60 (verify the engine reports it correctly if asked).

- [ ] **Step 5.5: Commit**

```bash
git add plugin/skills/needle-engine/SKILL.md tests/fixtures/single-clear-winner/expected.md
git commit -m "engine: score formula (proximity × weight × status), stub renderer"
```

---

### Task 6: Tiebreak rules and the tied-scores fixture

**Files:**
- Modify: `plugin/skills/needle-engine/SKILL.md`
- Create: `tests/fixtures/tied-scores/state/config.yml`
- Create: `tests/fixtures/tied-scores/state/projects/alpha.md`
- Create: `tests/fixtures/tied-scores/state/projects/beta.md`
- Create: `tests/fixtures/tied-scores/expected.md`

- [ ] **Step 6.1: Build the tied-scores fixture**

Two projects with outcomes designed to score within 0.10 of each other:
- `alpha.md`: outcome at 4/5 done, weight 3, in-progress → score 0.80
- `beta.md`: outcome at 3/4 done, weight 3, in-progress → score 0.75 (within 0.10 of alpha)

Per spec §6.3, tiebreak prefers fewer absolute steps_remaining. Alpha has 1 remaining, beta has 1 remaining — still tied. Then prefer recent activity (no momentum signal yet); then deadline; then alphabetical slug. **Expected winner: alpha** (alphabetical).

- [ ] **Step 6.2: Add "Tiebreak" subsection to SKILL.md**

```markdown
## Tiebreak

When the top two `score` values are within `tiebreak_window` (default `0.10`):
1. Prefer the candidate with **fewer absolute `steps_remaining`**.
2. Else, prefer the project with more recent activity:
   - Code project: most recent commit timestamp (Task 7's momentum data).
   - Non-code: latest `last_check_in`.
3. Else, prefer the candidate whose project has a closer `due` (or any `due` at all).
4. Else, alphabetical by project slug.

Apply tiebreaks in order — each rule must produce a strict ordering before falling to the next.
```

- [ ] **Step 6.3: Run the tied-scores fixture**

```bash
bash scripts/run-fixture.sh tied-scores
```

Expected: winner is `alpha`.

- [ ] **Step 6.4: Commit**

```bash
git add plugin/skills/needle-engine/SKILL.md tests/fixtures/tied-scores/
git commit -m "engine: tiebreak rules + tied-scores fixture"
```

---

### Task 7: Momentum bonus and the git-log live signal

**Files:**
- Modify: `plugin/skills/needle-engine/SKILL.md`
- Modify: `tests/fixtures/single-clear-winner/state/projects/apex.md` (set `root` to a real local repo for the smoke test)

- [ ] **Step 7.1: Add "Live signals" section to SKILL.md**

```markdown
## Live signals (momentum)

For each project, determine `has_recent_activity`:
- **Code project** (`type: code`, `root` set): run `git -C <root> log --since=7.days --pretty=oneline` (use the Bash tool). If output is non-empty, `has_recent_activity = true`. If the command fails (not a repo, path doesn't exist, etc.), set `has_recent_activity = false` and add a per-project warning to the run's `errors` list (e.g. "[!] apex: root path not a git repo — treating as non-code for momentum").
- **Non-code project** (`root: null`): `has_recent_activity = (today - last_check_in) <= 7 days`.

`momentum_bonus = 0.15 if has_recent_activity else 0`

Add `momentum_bonus` to the score (additive, not multiplicative).
```

- [ ] **Step 7.2: Update `single-clear-winner` expected.md**

If apex.md's `root` points at a real repo with a recent commit, the score becomes `0.60 + 0.15 = 0.75`. Update `expected.md` rationale to include "you moved on this in the last week."

- [ ] **Step 7.3: Run the fixture**

```bash
bash scripts/run-fixture.sh single-clear-winner
```

- [ ] **Step 7.4: Commit**

```bash
git add plugin/ tests/
git commit -m "engine: momentum bonus from git log (last 7 days)"
```

---

### Task 8: Deadline bonus with overdue clamp

**Files:**
- Modify: `plugin/skills/needle-engine/SKILL.md`
- Create: `tests/fixtures/deadline-pressure/state/config.yml`
- Create: `tests/fixtures/deadline-pressure/state/projects/launch.md` (outcome with `due` 3 days out)
- Create: `tests/fixtures/deadline-pressure/expected.md`

- [ ] **Step 8.1: Add "Deadline bonus" subsection to SKILL.md**

```markdown
## Deadline bonus

For each candidate outcome:
- If `due` is not set: `deadline_bonus = 0`.
- If `due` is set:
  ```
  raw_pressure   = (deadline_window_days - days_until_due) / deadline_window_days
  pressure       = min(1.0, max(0, raw_pressure))   # clamp to [0, 1]; overdue caps at 1
  deadline_bonus = pressure * deadline_bonus_max
  ```
  Where `deadline_window_days` and `deadline_bonus_max` come from config (defaults 14 and 0.40).

`days_until_due` = (`due` date - today's date) in calendar days. Positive means future, negative means overdue. Clamping at 1 means a 3-days-overdue outcome and a 30-days-overdue outcome get the same bonus (the configured max).

Add `deadline_bonus` to the score (additive).
```

- [ ] **Step 8.2: Build the deadline-pressure fixture**

`launch.md` with one outcome: 1/4 done, weight 3, in-progress, due 3 days from today.
Score = `(1/4) × 1.0 × 1.0 + 0 + ((14-3)/14) × 0.40 = 0.25 + 0.314 = 0.564`.

- [ ] **Step 8.3: Run the fixture**

```bash
bash scripts/run-fixture.sh deadline-pressure
```

Verify the engine reports the deadline component contributing.

- [ ] **Step 8.4: Commit**

```bash
git add plugin/ tests/fixtures/deadline-pressure/
git commit -m "engine: deadline bonus with overdue clamp"
```

---

### Task 9: Confidence floor and "no clean pick" fallback

**Files:**
- Modify: `plugin/skills/needle-engine/SKILL.md`
- Create: `tests/fixtures/all-blocked/state/config.yml`
- Create: `tests/fixtures/all-blocked/state/projects/stuck.md` (all outcomes blocked or done)
- Create: `tests/fixtures/all-blocked/expected.md`

- [ ] **Step 9.1: Add "No clean pick" fallback section to SKILL.md**

Use spec §6.5's exact template. Trigger when filtered candidate list is empty OR when top score < `confidence_floor` (default 0.40).

- [ ] **Step 9.2: Build the all-blocked fixture**

`stuck.md` with two outcomes both `blocked: <reason>` and one `done`.

- [ ] **Step 9.3: Run the fixture**

```bash
bash scripts/run-fixture.sh all-blocked
```

Expected: engine emits the "no clean pick" output with `/needle-update` suggestion.

- [ ] **Step 9.4: Commit**

```bash
git add plugin/ tests/fixtures/all-blocked/
git commit -m "engine: confidence floor + no-clean-pick fallback"
```

---

### Task 10: Render full brief — rationale flags and runners-up

**Files:**
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 10.1: Replace the stub renderer with the full one**

```markdown
## Render the brief

Construct the brief from these pieces:

### Header line
`# Move the Needle — <YYYY-MM-DD today>`

### Pick line
`**Today: <project-slug> — <outcome-title>**`

### Rationale (2–3 sentences)
Build from the winning outcome's `rationale_components` flags. Each flag has a fixed sentence template:
- `near_done` → "<N> step(s) from done" (where N = `steps_remaining`)
- `high_weight` → "weighted <weight>/5"
- `recent_activity` → "you moved on this in the last week"
- `imminent_deadline` → "due in <days_until_due> days" (or "overdue by <abs(days)> days" if negative)

Always include `near_done`. Include `high_weight` if `weight >= 4`. Include `recent_activity` if `has_recent_activity`. Include `imminent_deadline` if `due` is set and `days_until_due <= 14`.

Concatenate with semicolons; first letter capitalized; period at end. Maximum three components — if more apply, drop in this priority: imminent_deadline > high_weight > recent_activity > near_done.

### Next actions
The first 1–2 unchecked checkbox steps under the winning outcome. Format:
```
Next:
  · <step text>
  · <step text>
```
If the outcome has zero unchecked steps but a due date, output: `Next: ship it.`

### Runners-up line
If at least one other candidate exists, append:
```
(runners-up: <project>/<outcome-short> • <score:.2f> — /needle-pick <project>)
```
`<outcome-short>` = first ~30 chars of the outcome title. List up to 2 runners-up.

### Errors line (only if any)
If the run accumulated parse errors, append:
```
[!] errors: <count> — see /needle-status
```
```

- [ ] **Step 10.2: Re-run all fixtures**

```bash
for f in empty single-clear-winner tied-scores deadline-pressure all-blocked; do
  echo "=== $f ===" && bash scripts/run-fixture.sh "$f" || true
done
```

Update each `expected.md` to match the now-richer brief. Eyeball each diff.

- [ ] **Step 10.3: Commit**

```bash
git add plugin/ tests/fixtures/
git commit -m "engine: full brief renderer with rationale flags and runners-up"
```

---

## Phase 3 — Caching, the cron, and the remaining commands

### Task 11: today.md schema, cache logic, and live recompute

**Files:**
- Modify: `plugin/commands/needle.md`
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 11.1: Add today.md write step to engine SKILL.md**

After "Render the brief," add:

```markdown
## Write today.md

After rendering the brief, write the full output to `<state>/today.md` (overwrite). The header line `# Move the Needle — YYYY-MM-DD` is the canonical date marker for cache freshness.
```

- [ ] **Step 11.2: Replace `plugin/commands/needle.md` with the full cache-aware version**

Spec §8.5:

```markdown
---
name: needle
description: Show today's move-the-needle pick. Reads the cached today.md if it's fresh; otherwise computes live via the needle-engine skill.
---

1. Resolve `<state>` = `$HOME/.claude/move-the-needle`.
2. If `<state>/today.md` does not exist, jump to step 5.
3. Read the first non-empty line of `<state>/today.md`. If it does NOT match `# Move the Needle — YYYY-MM-DD`, treat the cache as corrupt and jump to step 5.
4. Parse the date. If it equals today AND the file's mtime is within `freshness.briefing_ttl_hours` hours from `<state>/config.yml` (default 12):
   - Display the file's contents.
   - Exit.
5. Invoke the needle-engine skill to compute today's pick. The engine writes `<state>/today.md` itself. Display the result.

The `/needle` cache-miss path is read-only on the registry — the engine MUST NOT modify any file under `<state>/projects/` or `<state>/overrides.jsonl` during a live recompute. Only the explicit Update flow (`/needle-update`) and Override flow (`/needle-pick`) write to those files, and only after `y` confirmation. See Task 19 for the full read-only contract.
```

- [ ] **Step 11.3: Manual smoke test**

Set up a real state directory at `~/.claude/move-the-needle/` with one project. Run `/needle`. Verify today.md is created. Run `/needle` again — verify it reads from cache (no engine activation, fast).

- [ ] **Step 11.4: Commit**

```bash
git add plugin/
git commit -m "/needle cache logic with today.md schema"
```

---

### Task 12: `/needle-update` — conversational refresh

**Files:**
- Create: `plugin/commands/needle-update.md`
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 12.1: Add "Update flow" section to engine SKILL.md**

```markdown
## Update flow (invoked by /needle-update)

When `/needle-update [project]` activates the engine:

1. If no project arg, pick the project with the highest `staleness_days` where `weight > 0`. If all projects are fresh (<7 days), tell the user "All projects are recent — nothing to refresh. /needle-update <slug> to refresh a specific one."
2. Read the project file. Summarize current outcomes (titles + status + steps_done/total).
3. Ask: "What's changed since `<last_check_in>`?"
4. Parse the user's reply. Match against allowed edit patterns (spec §7.4):
   - "X is more urgent" / explicit date → propose `due` change
   - "Y is no longer important" / "back-burner" → propose `weight` decrease
   - "X is blocked" / "waiting on Z" → propose status change to `blocked: <reason>`
   - "I finished X" / "shipped" → propose status `done` + move to `## Archived`
   - "Z isn't a real outcome" → propose move to `## Archived`
   - vague / unmatched → no edit; tell user "Got it — no registry change. Anything else?"
5. **Cap: at most one diff per conversation.** If user describes multiple changes, propose the most impactful one and say "That's a bigger update — let's do `/needle-update <slug>` again for the rest."
6. Show the proposed diff (filename + before → after). Ask `(y/edit/n)`.
7. On `y`: apply the diff, update `last_check_in: <today>`, write the file. Delete `<state>/today.md` (cache invalidation).
8. On `edit`: ask "What should change about the diff?" — apply once, no further edits.
9. On `n`: log nothing, exit.
10. Confirm: `Applied. last_check_in → <today>. /needle to see how it affects today's pick.`
```

- [ ] **Step 12.2: Write `plugin/commands/needle-update.md`**

```markdown
---
name: needle-update
description: Refresh a project's state in the move-the-needle registry through guided conversation. Optionally takes a project slug; if omitted, picks the project most needing a check-in. Invokes the needle-engine skill's update flow.
arguments:
  - name: project
    description: Project slug (optional)
    required: false
---

Invoke the needle-engine skill to run its update flow on the project named in $ARGUMENTS (or the stalest active project if no argument was provided).
```

- [ ] **Step 12.3: Manual smoke test**

Run `/needle-update apex`. Tell it "OAuth flow's error states UI is in." Verify it proposes the diff (check off `Error states UI`). Apply with `y`. Verify the file changed and today.md was deleted.

- [ ] **Step 12.4: Commit**

```bash
git add plugin/
git commit -m "/needle-update with conversational diff (cap: 1 diff)"
```

---

### Task 13: `/needle-pick` — override + conversational tuning

**Files:**
- Create: `plugin/commands/needle-pick.md`
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 13.1: Add "Override flow" section to engine SKILL.md**

```markdown
## Override flow (invoked by /needle-pick)

When `/needle-pick <project> [reason]` activates the engine:

(Note: `overrides.jsonl` is a state file, not a registry file. Spec §7.5 explicitly permits writing it before the conversation begins — that is not a guardrail violation. Registry files are only `<state>/projects/*.md`.)

1. If `<project>` doesn't exist as a registry slug, fuzzy-match (Levenshtein distance ≤ 3) against existing slugs. Suggest the closest, list all. Exit.
2. Compute today's pick (without overriding) so we can log what the engine *would* have picked. Call this `picked_by_skill`.
3. Compute today's pick *for the user-named project* (highest-scoring outcome of theirs that passes filtering). Call this `overrode_to`. If the project has no candidate outcomes, surface the "no candidate" message and abort the override.
4. Append a line to `<state>/overrides.jsonl`:
   ```json
   {"date":"<YYYY-MM-DD>","picked_by_skill":"<picked_project>/<picked_slug>","overrode_to":"<project>/<outcome_slug>","reason":"","edits_applied":[]}
   ```
5. Write the override briefing to `<state>/today.md` using the same renderer, but with the overridden outcome as the winner.
6. If the user invoked with `--silent`: stop here. Display the brief. Exit.
7. Otherwise ask: "Switching today's pick to <project>. What makes it the better call right now?"
8. Parse the reason against §7.4 patterns. Propose **at most one** registry diff. Show the diff and the score impact ("This would have made <project> today's pick — score X vs Y").
9. On `y`: apply the diff. Update the overrides.jsonl line's `reason` and `edits_applied`. Delete `today.md` so the next `/needle` recomputes against the updated registry.
10. On `n`: update the overrides.jsonl line's `reason` only.

If the user passes a free-text reason inline (e.g. `/needle-pick apex "demo Friday"`), skip step 7's question and go directly to step 8.
```

- [ ] **Step 13.2: Write `plugin/commands/needle-pick.md`**

```markdown
---
name: needle-pick
description: Override today's move-the-needle pick. Asks why and may propose a registry edit (capped at 1 diff). Pass --silent to skip the conversation, or provide a reason inline.
arguments:
  - name: project
    description: Project slug to switch to
    required: true
  - name: reason
    description: Optional reason (or --silent to skip)
    required: false
---

Invoke the needle-engine skill's override flow with arguments: $ARGUMENTS.
```

- [ ] **Step 13.3: Manual smoke test**

Run `/needle-pick book "investor demo Friday"`. Verify:
- today.md updates to show book as the pick
- overrides.jsonl gets a new line
- engine proposes adding a `due` date to the relevant outcome
- accepting `y` updates the project file

- [ ] **Step 13.4: Commit**

```bash
git add plugin/
git commit -m "/needle-pick override + conversational tuning"
```

---

### Task 14: `/needle-status` and drift detection

**Files:**
- Create: `plugin/commands/needle-status.md`
- Modify: `plugin/skills/needle-engine/SKILL.md`
- Create: `tests/fixtures/drift-pattern/state/...` (registry + populated overrides.jsonl)
- Create: `tests/fixtures/drift-pattern/expected.md`

- [ ] **Step 14.1: Add "Status view" + "Drift detection" sections to engine SKILL.md**

```markdown
## Status view (invoked by /needle-status)

Render a portfolio view:

```
# Move the Needle — Portfolio status (<YYYY-MM-DD>)

Active projects: <count>

<for each active project, sorted by weight desc>:
  ## <name> (weight <N>/5, last check-in <X>d ago)
  - <outcome-title>: <status>, <steps_done>/<steps_total>
  - ...
```

Then call out:
- Stale projects (`staleness_days > stale_check_in_days`) with `[!] <slug> last touched <N>d ago — /needle-update <slug>`.
- Drift patterns (see below).
- Recent cron failures (read the most recent `<state>/logs/refresh-*.log`; if it ends in a non-zero exit indicator, surface).

## Drift detection

Read `<state>/overrides.jsonl`. For each line in the last 7 days, increment a counter for `(picked_by_skill_project, overrode_to_project)`. If any single source project (the one the engine kept recommending) was overridden ≥3 times in the last 7 days, emit this single tail line:

```
(7-day pattern: <picked_project> recommended <X>x, picked <Y>x. Want to revisit weights? /needle-update <picked_project>)
```

**Where the drift line surfaces:**
- **In `today.md`** (written by the engine whenever it computes a brief — both interactive `/needle` cache-miss and cron `refresh.sh`): include the drift line at the bottom of the brief if today is **Sunday** AND a pattern is detected. This means cache-hit `/needle` on Sunday displays the line for free (it's baked into today.md). On Monday the cron rewrites today.md without the line — natural, no extra state needed.
- **In `/needle-status`**: always include the drift line whenever a pattern is detected, regardless of day.

This deliberately matches spec §7.3's "Sunday's `/needle` invocation, or first run after Sunday" semantics: the cron fires at 7am Sunday and writes today.md with the drift line. If the user runs `/needle` later Sunday, it cache-hits and shows the same line. If the user runs `/needle` Monday morning before any new computation, today.md still has Sunday's date — cache invalidates by date mismatch, the engine recomputes with Monday's date and (per the rule above) does NOT include drift. That's the desired "fires once per Sunday" behavior. **No `.last-drift-shown` file is needed.**

**Edge case — laptop closed all Sunday:** if the cron misses Sunday entirely (laptop offline at the scheduled time, no retry per spec §8.6), the drift line for that week never gets baked into today.md. The user can still surface it any time via `/needle-status` (which always shows drift when present) — that's the backstop.
```

- [ ] **Step 14.2: Build the drift-pattern fixture**

A registry with at least 2 active projects and a hand-crafted `overrides.jsonl` containing 5 overrides in the last 7 days, all against the same source project.

- [ ] **Step 14.3: Write `plugin/commands/needle-status.md`**

```markdown
---
name: needle-status
description: Show the move-the-needle portfolio view — every active project, last check-in age, current outcomes, plus any drift patterns from recent overrides.
---

Invoke the needle-engine skill's status view.
```

- [ ] **Step 14.4: Run the drift fixture**

```bash
bash scripts/run-fixture.sh drift-pattern
```

Verify the drift line appears.

- [ ] **Step 14.5: Commit**

```bash
git add plugin/ tests/fixtures/drift-pattern/
git commit -m "/needle-status with drift detection"
```

---

### Task 15: `/needle-why` — full ranking debug view

**Files:**
- Create: `plugin/commands/needle-why.md`
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 15.1: Add "Why view" section to engine SKILL.md**

```markdown
## Why view (invoked by /needle-why)

Compute today's pick (same as /needle's live path) but render every candidate's score breakdown. Output:

```
# Move the Needle — Score breakdown (<YYYY-MM-DD>)

<for each candidate, sorted by score desc>:
  ### <project>/<outcome-title>
    score:               <X.XX>
    shipping_proximity:  <X.XX> (<steps_done>/<steps_total>)
    weight_factor:       <X.XX> (weight <N>)
    status_factor:       <X.XX> (<status>)
    momentum_bonus:      <X.XX>
    deadline_bonus:      <X.XX> (<reason>)
    rationale:           <comma-separated component flags>

Filtered out:
<for each outcome that didn't pass filtering>:
  · <project>/<outcome>: <reason — e.g. "blocked: legal review">
```

Show the final pick at the top with a single line: "Picked: <project>/<outcome> (score <X.XX>)". If no candidates passed filtering, say so explicitly.
```

- [ ] **Step 15.2: Write `plugin/commands/needle-why.md`**

```markdown
---
name: needle-why
description: Show the full move-the-needle ranking — every candidate's score breakdown plus filtered-out outcomes with reasons. Debug/trust view.
---

Invoke the needle-engine skill's why view.
```

- [ ] **Step 15.3: Manual smoke test**

Run `/needle-why` against a real registry with several outcomes. Verify scores are reasonable and filtering reasons are explicit.

- [ ] **Step 15.4: Commit**

```bash
git add plugin/
git commit -m "/needle-why debug view"
```

---

## Phase 4 — Cron, setup, and uninstall

### Task 16: refresh.sh + plist template

**Files:**
- Create: `plugin/scheduler/macos/refresh.sh`
- Create: `plugin/scheduler/macos/plist.template`
- Create: `plugin/scheduler/linux/README-coming-soon.md`
- Create: `plugin/scheduler/windows/README-coming-soon.md`

- [ ] **Step 16.1: Write `plugin/scheduler/macos/refresh.sh`**

Use the script body from spec §8.2 verbatim.

```bash
chmod +x plugin/scheduler/macos/refresh.sh
```

- [ ] **Step 16.2: Write `plugin/scheduler/macos/plist.template`**

Use spec §8.1's plist with `{{HOME}}`, `{{SCHEDULE_HOUR}}`, `{{SCHEDULE_MINUTE}}` placeholders.

- [ ] **Step 16.3: Write Linux/Windows placeholder READMEs**

Each says "v2 — placeholder. macOS-only in v1." with a one-line link back to the spec §12 future work section.

- [ ] **Step 16.4: Smoke test refresh.sh manually**

```bash
STATE=~/.claude/move-the-needle bash plugin/scheduler/macos/refresh.sh
cat ~/.claude/move-the-needle/today.md
ls ~/.claude/move-the-needle/logs/
```

Verify today.md is regenerated and a log file appears.

- [ ] **Step 16.5: Commit**

```bash
git add plugin/scheduler/
git commit -m "scheduler: macos refresh.sh + plist template"
```

---

### Task 17: `/needle-setup` — full first-run wizard

**Files:**
- Create: `plugin/commands/needle-setup.md`
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 17.1: Add "Setup flow" section to engine SKILL.md**

```markdown
## Setup flow (invoked by /needle-setup)

1. Run `uname -s`. If output ≠ `Darwin`, tell the user: "v1 supports macOS only. Linux/Windows are scaffolded for v2." Exit.
2. If `<state>/config.yml` already exists, ask: "Setup has run before. Re-run? (y/n)" — on `n`, exit.
3. Ask for `projects_root` (default: `$HOME/Desktop/Projects`). Verify the path exists.
4. Ask for the cron `hour` (default 7) and `minute` (default 0). Validate ranges.
5. Create directory tree:
   ```
   mkdir -p <state>/projects <state>/logs
   ```
6. Write `<state>/config.yml` using the schema from spec §4.3, with the user's answers. Preserve any keys already present in an existing file.
7. Copy `~/.claude/plugins/move-the-needle/scheduler/macos/refresh.sh` to `<state>/refresh.sh`. Make executable.
8. Render `~/Library/LaunchAgents/com.move-the-needle.morning.plist` from `plugin/scheduler/macos/plist.template`, substituting `{{HOME}}`, `{{SCHEDULE_HOUR}}`, `{{SCHEDULE_MINUTE}}`.
9. Bootstrap:
   ```
   launchctl bootout gui/$UID/com.move-the-needle.morning 2>/dev/null || true
   launchctl bootstrap gui/$UID ~/Library/LaunchAgents/com.move-the-needle.morning.plist
   launchctl print gui/$UID/com.move-the-needle.morning | head -20
   ```
10. Run a dry-run: `bash <state>/refresh.sh` and report success/failure.
11. Confirm: "Setup complete. Run /needle-add <path-or-name> to register your first project."
```

- [ ] **Step 17.2: Write `plugin/commands/needle-setup.md`**

```markdown
---
name: needle-setup
description: One-time interactive setup wizard for move-the-needle. Detects OS, asks for cron schedule and projects root, creates state directories, writes config, installs the macOS launchd job, and runs a dry-run refresh.
---

Invoke the needle-engine skill's setup flow.
```

- [ ] **Step 17.3: Add the setup-check guard to every command**

For `/needle`, `/needle-add`, `/needle-update`, `/needle-pick`, `/needle-status`, `/needle-why` — each command's first instruction should be:

```
If `$HOME/.claude/move-the-needle/config.yml` does not exist, say "move-the-needle isn't set up yet. Run /needle-setup." and exit.
```

Edit each command file to add this guard at the top.

**Skip the guard on `/needle-setup` and `/needle-uninstall`.** Setup must be runnable when no config exists (that's its purpose). Uninstall must be runnable when setup is half-installed or partially broken — making `/needle-uninstall` depend on a valid config could leave a user unable to clean up.

- [ ] **Step 17.4: End-to-end smoke test**

On a system without `~/.claude/move-the-needle/`:
1. Run `/needle` — expect "not set up" message.
2. Run `/needle-setup`. Walk through the wizard.
3. Verify state dir, config.yml, plist all created.
4. `launchctl print gui/$UID/com.move-the-needle.morning` shows the job.
5. Run `/needle` — expect "no projects registered."
6. Run `/needle-add` to register a test project.
7. Run `/needle` — expect a real brief.

- [ ] **Step 17.5: Commit**

```bash
git add plugin/
git commit -m "/needle-setup wizard with launchd install"
```

---

### Task 18: `/needle-uninstall`

**Files:**
- Create: `plugin/commands/needle-uninstall.md`
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 18.1: Add "Uninstall flow" section to engine SKILL.md**

```markdown
## Uninstall flow (invoked by /needle-uninstall)

1. `launchctl bootout gui/$UID/com.move-the-needle.morning 2>/dev/null` (idempotent).
2. `rm -f ~/Library/LaunchAgents/com.move-the-needle.morning.plist`.
3. Ask: "Also delete state directory at `<state>` (projects, override log, today.md, logs)? (y/n)" — default `n`.
4. On `y`: `rm -rf <state>`.
5. Confirm: "Uninstalled. Plugin source at `~/.claude/plugins/move-the-needle` is untouched — remove with `/plugin remove move-the-needle` if desired."
```

- [ ] **Step 18.2: Write `plugin/commands/needle-uninstall.md`**

```markdown
---
name: needle-uninstall
description: Remove the move-the-needle launchd job and (optionally) the state directory. Plugin source is left in place; remove via /plugin remove if desired.
---

Invoke the needle-engine skill's uninstall flow.
```

- [ ] **Step 18.3: Smoke test**

Run `/needle-uninstall`, choose to keep state. Verify:
- Plist file is gone
- `launchctl print gui/$UID/com.move-the-needle.morning` returns "could not find service"
- State dir survives

Then re-run `/needle-setup` and verify everything reinstalls clean.

- [ ] **Step 18.4: Commit**

```bash
git add plugin/
git commit -m "/needle-uninstall with state preservation option"
```

---

### Task 19: Read-only-during-cron enforcement

**Files:**
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 19.1: Add a top-of-skill mode-detection note**

At the very top of the skill body (after frontmatter):

```markdown
## Run mode

The engine runs in one of two modes. Mode is determined by a strict, deterministic rule — not by inference.

**Mode detection (hard rule):**
- If the invoking prompt contains the literal token `non-interactively` (the exact string), mode = **cron**.
- Otherwise, mode = **interactive**.

This token is emitted verbatim by `scheduler/macos/refresh.sh` (see spec §8.2 / Task 16). Interactive command invocations from `/needle`, `/needle-update`, etc. never include it. When in doubt, default to cron — the read-only stance is always safe.

**File write permissions by mode:**

| Path | Interactive | Cron |
|---|---|---|
| `<state>/today.md` | yes (overwrite) | yes (overwrite) |
| `<state>/logs/refresh-*.log` | n/a (logged by refresh.sh, not the engine) | n/a (same) |
| `<state>/projects/*.md` | yes, only after explicit user `y` confirmation | **NEVER** |
| `<state>/overrides.jsonl` | yes (append, on `/needle-pick`) | **NEVER** |
| `<state>/config.yml` | yes, only via `/needle-setup` | **NEVER** |

In **cron mode**, the engine MUST limit its writes to `<state>/today.md`. Any branch that proposes a registry edit (Update flow, Override flow) is unreachable in cron mode — the entry points for those are slash commands, which never trigger from `refresh.sh`.

**Defensive guard:** if a future change ever causes the engine to attempt a write to any path NOT in the cron column of the table during cron mode, the engine MUST abort that write, log a one-line violation marker (`[!] cron-mode write violation: <path>`) to stdout (which lands in `<state>/logs/refresh-*.log`), and continue with the rest of the briefing. Never silently skip — the log entry is how the human sees the breach.
```

- [ ] **Step 19.2: Audit every "edit registry" branch in SKILL.md**

For each section that proposes a registry edit (Update flow, Override flow), confirm the language explicitly requires user confirmation `y`. The non-interactive guard above should naturally prevent these branches from firing during cron, but make sure no instruction reads "edit the file" without an `if mode == interactive` guard.

- [ ] **Step 19.3: Smoke test**

Run `bash plugin/scheduler/macos/refresh.sh` against a registry with stale data. Verify:
- today.md updates
- No project file is modified
- Mtimes of all `projects/*.md` are unchanged

- [ ] **Step 19.4: Commit**

```bash
git add plugin/
git commit -m "engine: enforce read-only on registry during non-interactive runs"
```

---

## Phase 5 — Error handling, smoke tests, distribution

### Task 20: Error handling pass — malformed YAML, missing root

**Files:**
- Create: `tests/fixtures/malformed-yaml/state/...`
- Create: `tests/fixtures/malformed-yaml/expected.md`
- Create: `tests/fixtures/missing-root/state/...`
- Create: `tests/fixtures/missing-root/expected.md`
- Modify: `plugin/skills/needle-engine/SKILL.md` (only if behavior is incomplete)

- [ ] **Step 20.1: Build malformed-yaml fixture**

Two project files: one valid, one with broken frontmatter (e.g. unbalanced `:` or unquoted special char).

- [ ] **Step 20.2: Build missing-root fixture**

A code project whose `root` path doesn't exist on disk.

- [ ] **Step 20.3: Run both fixtures**

```bash
bash scripts/run-fixture.sh malformed-yaml
bash scripts/run-fixture.sh missing-root
```

Expected:
- malformed-yaml: brief picks the valid project, with `[!] <broken-slug>: invalid frontmatter — skipping for today's pick.` line.
- missing-root: brief picks the project but with `[!] <slug>: root path <X> no longer exists. Treating as non-code (no git signals).` line.

- [ ] **Step 20.4: If the engine doesn't already handle these, update SKILL.md**

Add explicit "When parsing fails" and "When git command fails" branches to the parse and live-signals sections. They should NOT abort the whole run — just degrade that one project.

- [ ] **Step 20.5: Commit**

```bash
git add plugin/ tests/fixtures/malformed-yaml/ tests/fixtures/missing-root/
git commit -m "engine: graceful degradation for malformed YAML and missing roots"
```

---

### Task 21: Mixed code + non-code fixture

**Files:**
- Create: `tests/fixtures/mixed-code-and-non-code/state/...`
- Create: `tests/fixtures/mixed-code-and-non-code/expected.md`

- [ ] **Step 21.1: Build the fixture**

Three projects:
- `apex.md` — code project, real git repo, recent commits
- `book-draft.md` — non-code, last_check_in: today, weight 4
- `vidya.md` — non-code, last_check_in: 30 days ago, weight 5

Compute expected pick by hand: book-draft (high weight, recent check-in beats apex; vidya is stale so loses momentum).

- [ ] **Step 21.2: Run fixture and verify**

- [ ] **Step 21.3: Commit**

```bash
git add tests/fixtures/mixed-code-and-non-code/
git commit -m "fixture: mixed code and non-code project ranking"
```

---

### Task 22: Stale-project fixture and staleness nudge

**Files:**
- Create: `tests/fixtures/stale-project/state/...`
- Create: `tests/fixtures/stale-project/expected.md`
- Modify: `plugin/skills/needle-engine/SKILL.md`

- [ ] **Step 22.1: Add "Staleness nudge" to engine SKILL.md**

```markdown
## Staleness nudge

When rendering the brief or status view, for each project where `staleness_days > stale_check_in_days` (default 14), include this line above the pick (or in the status view's diagnostics section):

```
(haven't checked in on <slug> in <N>d — /needle-update <slug>)
```

If multiple stale projects exist, list up to 3.
```

- [ ] **Step 22.2: Build stale-project fixture**

A project with `last_check_in` 21 days ago and a code root with no recent commits.

- [ ] **Step 22.3: Run fixture and verify the nudge line appears**

- [ ] **Step 22.4: Commit**

```bash
git add plugin/ tests/fixtures/stale-project/
git commit -m "engine: staleness nudge for projects past stale_check_in_days"
```

---

### Task 23: Manual smoke checklist run

**Files:**
- Modify: `tests/SMOKE.md` (record completion)

- [ ] **Step 23.1: Run the entire `tests/SMOKE.md` checklist on the dev Mac**

Tick off each line item as you verify it.

- [ ] **Step 23.2: For any failures, file as separate fix tasks**

If 3+ items fail, return to Phase 4 and fix before continuing. Otherwise hotfix in place.

- [ ] **Step 23.3: Commit the ticked checklist**

```bash
git add tests/SMOKE.md
git commit -m "smoke: full v0.1.0 checklist run on macOS"
```

---

### Task 24: Full README

**Files:**
- Modify: `plugin/README.md`

- [ ] **Step 24.1: Replace the README skeleton with the full content**

Sections per spec §11.2:
- What it does (one paragraph)
- Prereqs (macOS, Claude Code CLI on PATH)
- Install (clone repo, run install-symlink.sh, run /needle-setup, run /needle-add)
- First-run walkthrough (example session)
- Commands reference (one-liner per command, total 8)
- File locations
- Uninstall steps
- Known limitations (macOS only, no concurrency safety, git-log-only signals, no notifications)
- Pointer to spec for design rationale

- [ ] **Step 24.2: Commit**

```bash
git add plugin/README.md
git commit -m "README: full install + commands + walkthrough + limitations"
```

---

### Task 25: Final integration smoke + tag v0.1.0

**Files:**
- (Verification only)

- [ ] **Step 25.1: Wipe state, run setup from scratch**

In Claude Code, run `/needle-uninstall` and choose `y` to also delete the state directory. If state still exists for any reason, force-clean from the shell:

```bash
rm -rf ~/.claude/move-the-needle
ls ~/Library/LaunchAgents/com.move-the-needle.morning.plist 2>&1   # expect: No such file
```

Then walk through, in Claude Code: `/needle-setup` → `/needle-add` (real project) → `/needle-add` (book draft) → `/needle` → `/needle-pick` → `/needle-update` → `/needle-status` → `/needle-why` → `/needle-uninstall`.

- [ ] **Step 25.2: Wait for the next cron fire (or kickstart manually)**

```bash
launchctl kickstart gui/$UID/com.move-the-needle.morning
sleep 30
cat ~/.claude/move-the-needle/today.md
cat ~/.claude/move-the-needle/logs/refresh-$(date +%F).log
```

Verify today.md regenerated cleanly.

- [ ] **Step 25.3: Tag v0.1.0**

```bash
git tag -a v0.1.0 -m "v0.1.0 — initial macOS release"
git log --oneline | head -30
```

- [ ] **Step 25.4: Final commit if anything dangling**

```bash
git status
git add . && git commit -m "v0.1.0 cleanup" || true
```

---

## Out-of-scope reminders (do NOT implement in v1)

- Linux / Windows schedulers
- Notifications
- GitHub PRs/issues or external task system signals
- Tag/category system
- Time tracking
- Project-dependency graphs
- Multi-machine sync
- File-locking for concurrent updates
- CI / GitHub Actions

These appear in spec §12 as v2/v3 candidates.

---

**End of plan.**
