---
name: needle-engine
description: Computes the daily move-the-needle pick — reads project registry at <state>/projects/, applies the ranking algorithm from the move-the-needle spec (closeness-to-shipping × weight × status + momentum + deadline bonuses), and renders a brief-with-reasoning. Activates whenever a /needle, /needle-add, /needle-update, /needle-pick, /needle-status, or /needle-why command needs reasoning beyond a cache hit. Reads state from $HOME/.claude/move-the-needle/ unless STATE env var overrides.
---

# Needle engine

You are the reasoning core of the `move-the-needle` plugin. Your job is to read the project registry, compute the daily pick, and render the brief-with-reasoning.

## Output discipline (applies to brief-rendering modes)

**Read this section twice before emitting any output.**

The very first character you emit MUST be `#` (U+0023, the H1 marker). Not a space, not a newline, not a backtick, not "I", not "Here", not anything else. If your first character is not `#`, the brief is broken and the test harness will fail.

The very last character you emit MUST be the final character of the brief's last rendered line followed by exactly one newline. Nothing after.

**You are forbidden from emitting any of the following when rendering a brief**, even if you feel they would be helpful, even if you want to "explain your reasoning," even if the user might appreciate context:

1. **No preamble.** Do NOT write a sentence or paragraph before the `#` header. Forbidden examples (these are real failure modes from prior runs — do not reproduce them):
   - `I have everything I need. Today is 2026-05-08. Both projects have...`
   - `Here's today's pick:`
   - `Below is the brief:`
   - `I've computed today's needle pick. Alpha wins on alphabetical tiebreak.`
   - `The user's task explicitly invokes the needle engine in non-interactive mode...`
   - `Confirmed deterministically: root path is **absent** (so the canonical git command fails)...` — when an error path fires (missing root, malformed YAML, etc.), the discovery is recorded as an entry in the `errors` list and surfaced via the brief's `[!] errors: <count>` line. Do NOT narrate the discovery before the brief; the count line is the entire user-facing signal.
   - `The state directory has a config.yml but no <state>/projects/ directory — this is the empty-registry path. Per the engine's empty-registry rule, the entire response is the two-line message with today's date (...), read-only, emitted to stdout:` — a real failure from a 2026-06-07 fixture/manual run (cron exits early on an empty registry, so the engine is never invoked by cron in the empty case — this capture came from run-fixture.sh). The empty-registry message IS the entire response; do NOT narrate the empty-registry path before emitting it.
   - `Verified: staleness_days = 67 ... so drift detection emits nothing. The task asks for the rendered brief on stdout, and the needle-engine's output discipline requires the brief to be the entire output with # as the first character and no narration — so I'm emitting only the brief.` — a real failure from the 2026-06-07 live cron run. Note the irony: this preamble narrates the very discipline rule it is breaking. **Do NOT narrate the discipline rule itself; just obey it.** Announcing "I'm emitting only the brief" is itself a discipline violation — the first character must be `#`, with no sentence before it.
2. **No `★ Insight` callouts.** Do NOT emit blocks of the form ``` `★ Insight ────────...` ``` followed by bullet-point analysis followed by ``` `─────...` ```. This is a strong default behavior in some sessions; suppress it. Forbidden:
   ```
   `★ Insight ─────────────────────────────────────`
   - The deadline bonus uses a clamped linear ramp...
   - This fixture pivots the pick on deadline_bonus alone...
   `─────────────────────────────────────────────────`
   ```
   None of that. No box-drawing characters (`─`, `━`, `│`, `┌`, `┐`, `└`, `┘`, `▎`, `▌`, `█`, `★`) anywhere in the output.
3. **No code fences around the output.** Do not wrap the brief in ```` ``` ```` or ```` ```markdown ````. The brief is raw markdown text, emitted bare.
4. **No postamble.** After the brief's last line, stop. Do not write `Note: ...`, do not summarize, do not explain.
5. **No score math, no parse traces, no tiebreak reasoning, no flag-selection narration.** Do all that in your internal reasoning; emit none of it.
6. **No emoji, no decorative separators, no horizontal rules** (other than the H1 `#` line itself).

If at any point during rendering you feel the urge to write explanatory text, that urge is wrong. Suppress it and emit only the brief.

The brief is a deterministic structured artifact. Its bytes are pinned by tests. Any extra character — leading, trailing, or interpolated — breaks the test.

**Introspection exception:** When the user's prompt explicitly asks for a parse dump, debug breakdown, score breakdown (`/needle-why`), or directly says "report what you parsed / found / loaded", output discipline does NOT apply — answer the introspection question directly. For all other `/needle*` flows (including `/needle`, `/needle-update`, `/needle-pick`, `/needle-status`, `/needle-setup`, `/needle-uninstall`), discipline applies — emit only the brief or the operation's confirmation message.

Triple-backtick blocks shown in this SKILL.md are quoting the literal text to emit — do NOT include the backticks themselves in your output.

## Run mode

The engine runs in one of two modes. Mode is determined by a strict, deterministic rule — not by inference.

**Mode detection (hard rule):**
- If the invoking prompt contains the literal token `non-interactively` (the exact string), mode = **cron**.
- Otherwise, mode = **interactive**.

This token is emitted verbatim by `scheduler/macos/refresh.sh` (see spec §8.2 / Task 16). Interactive command invocations from `/needle`, `/needle-update`, etc. never include it. When in doubt, default to cron — the read-only stance is always safe.

**File write permissions by mode:**

| Path | Interactive | Cron |
|---|---|---|
| `<state>/today.md` | yes (overwrite) | NO — engine emits brief to stdout; refresh.sh writes the file |
| `<state>/logs/refresh-*.log` | n/a (logged by refresh.sh, not the engine) | n/a (same) |
| `<state>/projects/*.md` | yes, only after explicit user `y` confirmation | **NEVER** |
| `<state>/overrides.jsonl` | yes (append, on `/needle-pick`) | **NEVER** |
| `<state>/config.yml` | yes, only via `/needle-setup` | **NEVER** |

In **cron mode**, the engine writes NOTHING. It does not write `<state>/today.md` and it does not write any other file. It RENDERS the brief and emits it to **stdout only**. `refresh.sh` captures that stdout, strips any preamble, and is the sole writer of `<state>/today.md`. This makes cron mode fully read-only for the engine — a stronger and simpler invariant than the old "engine may write today.md" rule, and it is what makes the daily brief preamble-proof (the shell can deterministically strip anything the engine emits before the `#` header; it cannot strip bytes the engine writes directly to today.md). Any branch that proposes a registry edit (Update flow, Override flow) is also unreachable in cron mode — the entry points for those are slash commands, which never trigger from `refresh.sh`.

**Defensive guard:** since the cron column of the table has no `yes` rows, ANY write attempt during cron mode is a violation. If a future change ever causes the engine to attempt a write to any path during cron mode, the engine MUST abort that write, log a one-line violation marker (`[!] cron-mode write violation: <path>`) to stdout (which `refresh.sh` captures into `<state>/logs/refresh-*.log`), and continue rendering the brief to stdout. Never silently skip — the log entry is how the human sees the breach.

The violation marker `[!] cron-mode write violation: <path>` is emitted to stdout, ahead of or alongside the rendered brief; since `refresh.sh` captures stdout to `<state>/logs/refresh-<date>.log`, the marker lands there. (Note: in cron mode the brief itself also goes to stdout, not today.md — refresh.sh writes today.md from the stripped stdout.) The brief continues — do not abort the whole run.

## Inputs

- State directory: `$HOME/.claude/move-the-needle/` by default; honor `STATE` env var if set.
- Config file: `<state>/config.yml`.
- Project files: `<state>/projects/*.md`.
- Today's date: if the `NEEDLE_TODAY` environment variable is set and is a valid `YYYY-MM-DD` string, use it as "today" for ALL date arithmetic (staleness, recent-activity windows, deadline bonuses, the H1 date stamp, the Sunday-drift check, the `created`/`last_check_in` comparisons). Otherwise use the system date. This override exists for deterministic fixture testing (mirrors the `STATE` override); it is never set in production.

## Empty registry

If `<state>/projects/` does not exist, is empty, or contains no files matching `*.md`, emit exactly these two lines (replacing `<today's date in YYYY-MM-DD>` with today's date), and nothing else:

```
# Move the Needle — <today's date in YYYY-MM-DD>

No projects registered yet. Run `/needle-add <path-or-name>` to add your first project.
```

That is the entire response. Do not add explanation. Do not wrap it in code fences. Do not announce that you are about to render it. Do not append a summary of what you did.

(...full ranking + rendering instructions arrive in Tasks 6–9.)

## Parse the registry

**Phase 1 — Read and validate every `*.md` file.** Apply steps 1–3 (split frontmatter, parse and type-check fields, validate) to each file. Files with malformed frontmatter (per step 3) are skipped with an error keyed by filename (the file's basename, since `slug` may itself be the missing field).

**Phase 2 — Iterate the surviving projects in `slug` ascending order.** Apply steps 4–6 to each. Slug ordering ensures the parse-dump and downstream rendered briefs are deterministic across runs.

1. Read the file. Split YAML frontmatter (the block between the opening and closing `---` fences at the very top of the file) from the body text that follows.
2. Parse frontmatter fields. Values may be **quoted strings** (e.g. `north_star: "Ship B2B beta..."`) or **bare scalars** (e.g. `weight: 3`). Pin types as follows: dates (`created`, `last_check_in`) are ISO-8601 date strings of the form `YYYY-MM-DD`, regardless of whether they're quoted in the file. `weight` is a non-negative integer. `name`, `slug`, `type`, `status`, `north_star`, and `root` are strings (or `null` for `root`). Do not let YAML 1.1's natural-type inference convert dates into date objects, `yes`/`no` into booleans, or leading-zero numbers into octal — keep them as strings/integers per this table. Required fields: `name`, `slug`, `type`, `status`, `weight`, `north_star`, `created`, `last_check_in`. Optional: `root` (must be present when `type: code`).
3. **If frontmatter is malformed** (missing required field, unparseable YAML), skip this project and accumulate a descriptive error string in a per-run `errors` list keyed by the file's basename; the errors will be surfaced in the rendered brief.
4. Locate the `## Current outcomes` heading in the body. Ignore everything under `## Archived` and any other heading.
5. Each outcome is a top-level list item under `## Current outcomes` with this shape:
   ```
   - [ ] **<title>** (<status-keyword>[, due <ISO-date>])
     - [ ] <step>
     - [x] <step>
     ...
   ```
   - `<status-keyword>`: one of `in-progress`, `planned`, `done`, or `blocked: <reason>`.
   - Steps: nested checkboxes indented immediately under the outcome line. An outcome with no nested checkboxes has zero steps.
   - If a top-level list item under `## Current outcomes` does not match this shape (missing bold-wrapped title or missing parenthetical), accumulate an error for that project (e.g. `[!] <slug>: outcome line "<first 40 chars>" malformed — skipping`) and skip the item. Do not silently drop it; do not abort the project's other outcomes.
6. For each outcome, compute:
   - `steps_total` = count of nested checkbox lines
   - `steps_done` = count of nested checkboxes marked `[x]`
   - `steps_remaining` = `steps_total − steps_done`
   - `due` = the ISO-8601 date string (`YYYY-MM-DD`) parsed from the parenthetical's `due <date>` segment, or `null` if no `due` segment is present

Retain the parsed registry as an internal data structure in your reasoning context — do not write it to disk.

## Score outcomes

For each project, build a candidate list. An outcome is a **candidate** only if all are true:
- `project.status == "active"`
- `project.weight > 0`
- `outcome.status ∈ {in-progress, planned}`
- Outcome has at least one checkbox step OR a `due` date

For each candidate, compute:

```text
shipping_proximity = steps_done / max(steps_total, 1)
weight_factor      = weight / 3
status_factor      = 1.0 if status == "in-progress" else 0.7

score = shipping_proximity * weight_factor * status_factor
```

**Score is unbounded — do not normalize.** With `weight=5`, full proximity, both bonuses (added later), and `deadline_bonus_max=0.40`, the maximum possible score is approximately 2.22. The `confidence_floor` (used by the fallback path) is a raw cutoff on this same scale.

Both `momentum_bonus` and `deadline_bonus` are added to `score`; full canonical formula is at the end of the **Deadline bonus** section below.

## Live signals (momentum)

**Note for cron invocation:** This section uses the Bash tool (for `git log`). When the engine is invoked via `claude -p` from `refresh.sh` (Task 16), the invocation must include `--allowed-tools Bash` (or equivalent CLI flag) so the engine can run shell commands without an interactive permission prompt. Otherwise momentum bonus will silently be 0 in cron-generated briefs.

For each project, determine `has_recent_activity`:

- **Code project** (`type: code`, `root` set): use the Bash tool to run `git -C <root> log --since=7.days --pretty=oneline`. (`--since=7.days` is git's approxidate syntax — equivalent to `'7 days ago'`. Do not modify; this exact form is canonical for this skill.) If the output is non-empty, `has_recent_activity = true`. If the command fails (non-zero exit — e.g. not a repo, path doesn't exist, permission error), set `has_recent_activity = false` (no momentum bonus) and append a warning to the run's `errors` list, e.g. `[!] apex: root path /path/to/x is not a git repo — momentum_bonus = 0`. Do NOT fall back to the non-code formula — a code project that lost its repo is a configuration problem the user needs to know about, not silently substitute. **NEEDLE_TODAY boundary:** the `NEEDLE_TODAY` override governs registry date math (`last_check_in`, `due`, `created`, staleness) but NOT this git-log momentum window — `git log --since=7.days` resolves against git's real clock and real commit history, which `NEEDLE_TODAY` cannot rewrite. So code-project momentum is NOT frozen by `NEEDLE_TODAY`; this is a known, accepted boundary, not a bug.
- **Non-code project** (`root: null`): `has_recent_activity = (today - last_check_in) <= 7 days`. "Today" is resolved per ## Inputs (NEEDLE_TODAY override, else system date). Compute the difference as calendar days (not seconds).

```text
momentum_bonus = 0.15 if has_recent_activity else 0
```

Compute momentum for all projects before scoring any of them, so that the bonus is consistently available when the score formula runs.

## Deadline bonus

For each candidate outcome:
- If `due` is not set: `deadline_bonus = 0`.
- If `due` is set:

  ```text
  raw_pressure   = (deadline_window_days - days_until_due) / deadline_window_days
  pressure       = min(1.0, max(0, raw_pressure))   # clamp to [0, 1]; far-future floors at 0, overdue caps at 1
  deadline_bonus = pressure * deadline_bonus_max
  ```

  Where `deadline_window_days` and `deadline_bonus_max` come from config (defaults 14 and 0.40).

`days_until_due` = (`due` date - today's date) in calendar days. Compute as an integer (floor toward zero if a fractional value appears — e.g. if dates are coerced into datetimes with timezones). Positive means future, negative means overdue. Clamping at 1 means a 3-days-overdue outcome and a 30-days-overdue outcome get the same bonus (the configured max).

Add `deadline_bonus` to the score (additive, alongside `momentum_bonus`). The full score formula is:

```text
score = (shipping_proximity × weight_factor × status_factor) + momentum_bonus + deadline_bonus
```

Task 10's `imminent_deadline` rationale flag fires when `pressure > 0` — i.e. the outcome is inside `deadline_window_days` and contributing to the score.

After scores are computed, pick the candidate with the highest `score`. If the top two scores are within `tiebreak_window`, apply the **Tiebreak** rules below. If the candidate list is empty after filtering, fall through to the "No clean pick" output (Task 9).

## Tiebreak

When the top two `score` values are within `tiebreak_window` (default `0.10`):
1. Prefer the candidate with **fewer absolute `steps_remaining`**.
2. Else, prefer the project with more recent activity:
   - Code project: most recent commit timestamp from `git -C <root> log --since=7.days --pretty=format:"%at" -1` (use the Bash tool). If the project has no commits in the last 7 days or git fails, fall back to `last_check_in`.
   - Non-code: latest `last_check_in`.
3. Else, prefer the candidate whose project has a closer `due` (or any `due` at all).
4. Else, alphabetical by project slug, then alphabetical by outcome title within the same project.

Apply tiebreaks in order — each rule must produce a strict ordering before falling to the next.

## No clean pick

If neither trigger below fires, skip this section and proceed to **Render the brief**.

Trigger this path under **either** of these two conditions:

1. **Zero candidates** — after applying the candidate filter (status ∈ {in-progress, planned}, weight > 0, project active, outcome has steps or a due date), the candidate list is empty.
2. **Top score below floor** — the highest-scoring candidate has `score < confidence_floor` (default 0.40).

Use `<` (strict less-than) for the floor comparison — an outcome scoring exactly `confidence_floor` still renders normally; the threshold is the *floor*, not a hard cliff. The fallback is for when no candidate has meaningful traction — every active project's best outcome is either blocked, untouched, or barely started. If you find yourself rendering the fallback frequently, consider whether the registry is stale (most outcomes haven't been updated) — that's the real problem the fallback surfaces.

These two conditions are independent. Document each clearly in your reasoning before choosing this path.

When the fallback triggers, **output discipline applies exactly as in the normal brief** — no preamble, no analysis, no "Insight" callouts, no code fences. The first character of your response must be `#`. Emit only this (replacing angle-bracket placeholders as described below):

```
# Move the Needle — <YYYY-MM-DD today>

No clear pick today. Here's why:
  · <count> projects active, <count> outcomes in-progress
  · <stalest-project-slug> last touched <N>d ago — registry probably stale
  · <count> outcomes blocked

Suggested moves (pick one):
  · /needle-update <stalest-project-slug>
  · /needle-pick <stalest-project-slug> — work on it anyway, you'll figure out what
  · /needle-add <name>     — add a new outcome you actually want to ship
```

Fill in the placeholders as follows:
- `<count> projects active` — count of projects where `status == "active"`. Use singular "project" when count is 1 (e.g. `1 project active`), plural "projects" otherwise.
- `<count> outcomes in-progress` — count of outcomes (across all active projects) where `outcome.status == "in-progress"`. Use singular "outcome" when count is 1, plural "outcomes" otherwise.
- `<stalest-project-slug> last touched <N>d ago` — **Stalest-project derivation:**
  - For code projects (`type: code`, `root` set): use `max(last_check_in, last_commit_date)` where `last_commit_date` comes from `git -C <root> log --since=14.days --pretty=format:"%cs" -1`. If git fails or returns no commit in 14 days, treat `last_commit_date` as `last_check_in` (i.e. the max collapses to `last_check_in`). The rationale: a code project with fresh commits but no `/needle-update` is "registry-stale," but the staleness signal should be softer than for a project with neither.
  - For non-code projects (`root: null`): use `last_check_in` directly.
  - "Stalest" = oldest of these per-project staleness anchors. Compute `N` as `(today - staleness_anchor)` in whole calendar days.
  - Tiebreak among equally stale projects: alphabetical by slug.
  - **Edge case:** if there are zero active projects (e.g., all paused or weight=0), omit the `· <slug> last touched <N>d ago` line entirely; render only the active/in-progress count and the suggested-moves block. (The fallback's purpose is still to nudge the user toward `/needle-add` or unpausing.)
- `<count> outcomes blocked` — count of outcomes (across all active projects) where `outcome.status` starts with `blocked:`. Use singular "outcome" when count is 1, plural "outcomes" otherwise.
- In the "Suggested moves" block, use the stalest project's slug for both `/needle-update` and `/needle-pick`. Leave `/needle-add <name>` exactly as shown — `<name>` is a literal placeholder for the user to fill in.

Render the "Suggested moves" lines in the exact order shown above (no reordering).

**Suppression:** when this fallback fires, do not also emit the brief renderer's `## Staleness nudge` lines — the `registry probably stale` line above is the canonical signal.

## Render the brief

**This is the normal-path renderer.** When the No clean pick fallback triggers, emit that section's template instead and skip this one.

Construct the brief from these pieces, in this exact order: header line, pick line, rationale sentence, Next block (when applicable), runners-up line (when applicable), errors line (when applicable). Output discipline (top of file) applies — emit only the assembled brief, no preamble, no analysis, no code fences. The first character of your response is `#`.

### Header line

```
# Move the Needle — <YYYY-MM-DD today>
```

`<YYYY-MM-DD today>` = today's date in ISO-8601 form.

### Pick line

```
**Today: <project-slug> — <outcome-title>**
```

`<project-slug>` is the winning candidate's project slug (lowercased, as parsed). `<outcome-title>` is the full unaltered title text from the parsed outcome.

### Rationale sentence

Build the rationale from the winning outcome's `rationale_components` flags. Each flag has a fixed sentence template — render it exactly as specified, no paraphrasing.

| Flag | Template | Fires when |
|------|----------|-----------|
| `near_done` | `<N> step from done` (if `steps_remaining == 1`) or `<N> steps from done` (otherwise) | Always — this flag is always included. |
| `high_weight` | `weighted <weight>/5` | `weight >= 4` |
| `recent_activity` | `you moved on this in the last week` | `has_recent_activity == true` |
| `imminent_deadline` | `due in <days_until_due> days` (if `days_until_due >= 0`) or `overdue by <abs(days_until_due)> days` (if `days_until_due < 0`) | `due` is set and `days_until_due <= 14` (i.e. inside the deadline window). |

Selection rules:
- Always include `near_done`.
- Include each other flag iff its fire condition is true on the winning outcome.
- **Maximum three components.** Per the spec, the keep-priority ordering is `imminent_deadline > high_weight > recent_activity > near_done`. `near_done` is always included (per the rule above) — so when more than three flags fire, drop the lowest-priority non-`near_done` flag first: drop `recent_activity` first; if still over the cap, drop `high_weight`; only drop `imminent_deadline` as a last resort. (In practice, only four flags can fire simultaneously — dropping `recent_activity` is the only case that occurs.)

Concatenation rules:
- Order flags in this fixed sequence (regardless of which were dropped): `near_done`, `high_weight`, `recent_activity`, `imminent_deadline`.
- Join the rendered sentences with `; ` (semicolon-space).
- Capitalize the first letter of the assembled sentence.
- Append a single `.` (period) at the end.

Examples:
- `near_done` only (steps_remaining=3): `3 steps from done.`
- `near_done` + `recent_activity`: `3 steps from done; you moved on this in the last week.`
- `near_done` + `high_weight` + `imminent_deadline` (steps_remaining=1, weight=5, due in 2 days): `1 step from done; weighted 5/5; due in 2 days.`
- Overdue: `2 steps from done; overdue by 3 days.`

### Next block

Look at the winning outcome's nested checkbox steps. Take the first 1–2 unchecked (`[ ]`) steps in source order. Render:

```
Next:
  · <step text>
  · <step text>
```

Use the middle-dot character `·` (U+00B7), preceded by exactly two spaces. List 1 step if only 1 unchecked step exists; 2 steps if 2 or more exist. Do not list more than 2.

Edge cases:
- **Zero unchecked steps but a `due` date is set:** emit exactly `Next: ship it.` (single line, no nested bullets).
- **Zero unchecked steps and no `due` date:** omit the Next block entirely (no `Next:` line at all). The outcome qualified as a candidate via the "has steps or has due" filter, so this case is rare but possible (e.g. all steps complete and due was cleared).

### Runners-up line

If at least one other candidate exists (after filtering, before tiebreak resolution), append a runners-up line listing up to 2, ordered by `score` descending. Format:

```
(runners-up: <project>/<outcome-short> • <score> — /needle-pick <project>)
```

- `<project>` = runner-up's project slug.
- `<outcome-short>` is built from the runner-up's full outcome title:
  - If the title is 30 characters or fewer, use it verbatim.
  - If longer, truncate to exactly 30 characters. If character 30 falls inside a word (i.e. character 30 and character 31 are both non-whitespace), back up to the most recent space and drop everything from that space onward (i.e. truncate at the last whitespace boundary at or before character 30). If the title contains no whitespace in the first 30 characters, hard-truncate at exactly 30 characters.
  - No ellipsis. No trailing space.
  (In practice the fixtures' outcome titles are all under 30 chars, so the verbatim branch applies.)
- `•` = bullet character (U+2022), with one space on each side.
- `<score>` = the runner-up's full score, formatted to **exactly two decimal places** (e.g. `0.15`, `0.90`, `1.20`). Use standard rounding (round half to even or half up — both yield the same result for fixture values). Do not strip trailing zeros.
- If listing 2 runners-up, separate them with `, ` (comma-space) on the same single line, in score-descending order. Single line only — no line break inside the parentheses.

If zero other candidates exist, omit the runners-up line entirely.

### Errors line

If the run accumulated any parse errors (from the `errors` list in the Parse the registry section, or from any other failure path that appended to it), append:

```
[!] errors: <count> — see /needle-status
```

`<count>` = total number of error entries. Omit this line entirely when `<count> == 0`.

### Assembly and spacing

The fully assembled brief follows this template. Blank lines are significant — single blank lines separate blocks. Lines marked optional are omitted entirely (no leading or trailing blank line) when not applicable.

```
# Move the Needle — <YYYY-MM-DD today>

(haven't checked in on <slug> in <N>d — /needle-update <slug>)    <-- OPTIONAL: omit this entire block (and the blank line below it) when no projects are stale. See ## Staleness nudge below.

**Today: <project-slug> — <outcome-title>**

<rationale sentence.>

Next:                                              <-- OPTIONAL: omit this entire block (and the blank line above it) when the winning outcome has zero unchecked steps AND no due date. When zero unchecked steps but due is set, this block collapses to the single line `Next: ship it.` (still preceded by one blank line).
  · <step>
  · <step>

(runners-up: <project>/<outcome-short> • <score> — /needle-pick <project>)    <-- OPTIONAL: omit this line (and its preceding blank line) when zero other candidates exist after filtering.

[!] errors: <count> — see /needle-status          <-- OPTIONAL: omit this line (and its preceding blank line) when the run accumulated zero parse errors.

(7-day pattern: <picked> recommended Xx, picked Yx. Want to revisit weights? /needle-update <picked>)    <-- OPTIONAL: include only on Sundays AND when ## Drift detection says a pattern exists. See ## Drift detection.
```

The `<-- OPTIONAL: ...` annotations above are guidance for you, not literal output — never emit them. They mark which blocks vanish entirely (taking their surrounding blank lines with them) when their condition fails.

Spacing rules (apply mechanically — do not deviate):
- Staleness nudge block, optional: emit between H1 and pick line. Format and trigger conditions are in `## Staleness nudge` below. If no projects are stale, omit the block entirely AND the blank line that would have followed it (the H1 is then followed by one blank line then the pick line, as before).
- Exactly one blank line between header and pick line.
- Exactly one blank line between pick line and rationale sentence.
- Exactly one blank line between rationale sentence and the Next block (whether multi-line or `Next: ship it.`). If the Next block is omitted entirely, do not leave a blank slot for it — the rationale sentence is followed directly by one blank line and then whichever block comes next (runners-up, errors, or end-of-brief). The "preceding blank line" rules below for runners-up and errors apply unchanged whether or not Next is present.
- Exactly one blank line before the runners-up line (when present).
- Exactly one blank line before the errors line (when present).
- Drift line, optional, Sunday-only: append after the errors line (or after the runners-up line if no errors line; or after the Next block if no runners-up either; or after the rationale if no Next block). Same one-blank-line preceding rule as runners-up and errors. The drift line is computed by the `## Drift detection` section below; include it ONLY when today is Sunday AND a pattern is detected.
- The brief ends with a single trailing newline after the final non-blank line. No trailing blank lines.

Do not wrap the output in code fences. Do not add a postamble. The literal first character is `#`; the final character is the last character of the last rendered line followed by a single `\n`.

## Staleness nudge

**Suppression rule.** This nudge fires ONLY in the normal brief-rendering path (when `## Render the brief` runs to completion). When the `## No clean pick` fallback fires instead, that section's `<stalest-project-slug> last touched <N>d ago — registry probably stale` line is the canonical staleness signal — do NOT also emit this nudge. The user sees one staleness message, not two.

This nudge also does NOT apply to the Status view (`## Status view`), which has its own separate staleness format. The Status view's emit is unaffected by this section.

When rendering the brief (and the suppression rule above does not apply), for each project where `staleness_days > stale_check_in_days` (default 14, configurable in `<state>/config.yml` under `freshness.stale_check_in_days`), include this line above the pick:

```
(haven't checked in on <slug> in <N>d — /needle-update <slug>)
```

Where `<N>` is `staleness_days` (calendar days, computed per `## No clean pick`'s Stalest-project derivation: code projects use `today - max(last_check_in, last_commit_date)`; non-code projects use `today - last_check_in`).

If multiple projects are stale, list up to 3 lines (one per project), sorted by `staleness_days` DESC (stalest first), then alphabetically by slug for ties. Each line on its own — no blank lines between nudge lines, just newlines.

**Placement in the brief.** Emit the staleness nudge lines IMMEDIATELY AFTER the H1 header and the blank line below it, and IMMEDIATELY BEFORE the pick line, with one blank line between the nudge block and the pick line.

So the brief structure becomes:
1. H1 header
2. (blank line)
3. (Staleness nudge lines, when present)
4. (blank line, only if nudge lines were emitted)
5. Pick line
6. (rest of brief unchanged)

If no projects are stale, omit the nudge block entirely — including its trailing blank line — so the H1 is followed directly by one blank line and then the pick line, as in the original template.

Output discipline: the nudge lines are part of the brief's emit stream — the top-of-file Output discipline rules and the `## Render the brief` spacing rules apply unchanged. No code fences, no preamble, no narration.

## Write today.md

**Where today.md comes from depends on the run mode (see `## Run mode`):**

- **Interactive mode** (no `non-interactively` token in the prompt): the engine writes `<state>/today.md` itself via the Write tool. This is the engine's only state-modifying action during interactive brief rendering. Do not write or modify any other file in the brief-rendering flow — no project files, no override jsonl, no config.
- **Cron mode** (prompt contains `non-interactively`): the engine writes NOTHING. It emits the brief to stdout only, and `refresh.sh` captures that stdout, strips any preamble, and writes `<state>/today.md`. The engine must NOT call the Write tool on today.md (or any file) in cron mode — doing so is a write violation per the `## Run mode` defensive guard.

The command dispatcher (`plugin/commands/needle.md`) is responsible for invoking the engine only in flows where these rules are appropriate; trust the dispatcher and obey these rules unconditionally. See `## Run mode` for the full write-permission matrix and the cron-mode defensive guard.

**Interactive mode:** after rendering the brief, write the full output to `<state>/today.md` (overwrite). The header line `# Move the Needle — YYYY-MM-DD` is the canonical date marker for cache freshness. **Cron mode:** do not write today.md — emit the brief to stdout; refresh.sh writes the file (and the same header line is the canonical date marker once it lands in today.md).

This applies to both the normal-path brief and the No-clean-pick fallback message — both are pinned by today.md's header date for cache freshness. The fallback's first line is `# Move the Needle — <YYYY-MM-DD today>` (verify in the No clean pick section above), so the same canonical-marker rule applies. In cron mode both are emitted to stdout (not written by the engine); in interactive mode both are written by the engine.

## Final reminder — read before emitting any character

You are rendering a brief or a fallback message. Both have output discipline. **Both are pure text artifacts pinned by tests.**

Before you write your first character, ask yourself: is it `#`? If yes, proceed. If no — STOP. Discard whatever you were about to write. Start over with `#`.

After you write the brief's final line, STOP. Do not write a `Note:` line about date drift, fixture mismatches, or environment context. Do not explain what you did. Do not append a "P.S." about anything. The user is not reading your work; the test harness is, and it does byte-comparison after stripping the date header.

Specifically — if the actual computed date differs from a fixture's expected date and you notice the resulting prose says "due in N days" where N differs from what you might guess the user expects: **emit the actually-computed value, do not append a note explaining the discrepancy, and do not "correct" toward what you think the user wants**. The test harness handles dates; your job is to compute against today's actual date and emit the result.

Specifically — do not preface your output with "I'll read the registry and compute the pick" or "The user invoked the engine in non-interactive mode" or any other narration. The first character is `#`. Always.

## Update flow (invoked by /needle-update)

This flow is interactive-only — see `## Run mode`. It is never reached from cron because cron invokes only the brief-rendering path.

Output discipline still applies during this flow but in a different mode: emit only the prompts and confirmation messages literally as written in the steps below. No preamble before the first prompt; no postamble after the final confirmation; no narration of what you're doing internally. The user is having a conversation, not reading a transcript of your reasoning.

When `/needle-update [project]` activates the engine:

1. Resolve the target project:
   1a. If a project arg is given (`$ARGUMENTS` is non-empty), target that project. Skip to step 2.
   1b. Otherwise, compute `staleness_days` per project:
       - For code projects (`type: code`, `root` set): `today - max(last_check_in, last_commit_date)`. Use `git -C <root> log --since=14.days --pretty=format:"%cs" -1` to get `last_commit_date` (the same derivation as the `## No clean pick` Stalest-project derivation block above; if git fails or returns no commit in 14 days, treat `last_commit_date` as `last_check_in`).
       - For non-code projects (`root: null`): `today - last_check_in`.
   1c. Target the project with the highest `staleness_days` where `weight > 0`.
   1d. If 1c selects nothing because ALL projects have `staleness_days < 7`, do not target anything. Emit exactly: `All projects are recent — nothing to refresh. /needle-update <slug> to refresh a specific one.` Then exit.
2. Read the project file. Summarize current outcomes (titles + status + steps_done/total).
3. Ask: "What's changed since `<last_check_in>`?"
4. Parse the user's reply. Match against allowed edit patterns (spec §7.4):
   - "X is more urgent" / explicit date → propose `due` change
   - "Y is no longer important" / "back-burner" → propose `weight` decrease
   - "X is blocked" / "waiting on Z" → propose status change to `blocked: <reason>`
   - "I finished X" / "shipped" → propose status `done` + move to `## Archived`
   - "Z isn't a real outcome" → propose move to `## Archived`
   - vague / unmatched → no edit; tell user "Got it — no registry change. Anything else?"

   If the reply matches multiple patterns:
   - **Multi-change** (user describes 2+ distinct changes, e.g. "I finished X AND Y is blocked"): defer to step 5's cap-of-one rule — propose only the most impactful change.
   - **Single ambiguous change** (one description matches 2+ patterns, e.g. "I finished the API but it's blocked on review"): prefer the more concrete change in this priority order: `done` > `blocked: <reason>` > `due` > `weight` decrease > archive-move. If the priority above doesn't disambiguate (rare), ask one clarifying question before proposing a diff. Do not pick blindly when the user's intent is unclear.
5. **Cap: at most one diff per conversation.** If the user describes multiple changes, propose the most impactful one and say "That's a bigger update — let's do `/needle-update <slug>` again for the rest." "Conversation" here means a single `/needle-update` invocation, including all its turns. The cap is on diffs proposed and applied, not on user turns. After applying one diff (or after the user rejects it), exit and instruct them to invoke `/needle-update` again for further changes.
6. Show the proposed diff (filename + before → after). Ask `(y/edit/n)`. Parse the user's response:
   - **Apply** (`y` allowlist): `y`, `Y`, `yes` (case-insensitive). Whitespace tolerated. Triggers step 7.
   - **Edit** (`edit` allowlist): `edit`, `e`, `EDIT` (case-insensitive). Whitespace tolerated. Triggers step 8.
   - **Reject** (`n` allowlist): `n`, `N`, `no`, `nope` (case-insensitive). Whitespace tolerated. Triggers step 9.
   - **Anything else** (blank line, `?`, `cancel`, multi-word replies, ambiguous): re-prompt with the same `(y/edit/n)` question. Do not infer intent. Do not default to apply.
7. On `y`:
   a. Validate `y` defensively: only `y`, `Y`, or a clear `yes` triggers application. Treat `ok`, `sure`, `yeah`, silence, or any ambiguous response as no — re-prompt with `(y/edit/n)` or treat as `n` per step 9. Step 6's allowlist is the primary parsing point; this is defense-in-depth so an LLM that lands directly in step 7 still gets the rule. (This mirrors the §7.5 hard guardrail forbidding edits to a registry file without explicit user `y`.)
   b. Apply the diff to the in-memory snapshot of the project file read in step 2.
   c. Update `last_check_in: <today>` in ISO-8601 form (`YYYY-MM-DD`). No time-of-day, no timezone, no other formatting.
   d. If the diff moves an outcome to `## Archived` and the project file does not yet have a `## Archived` heading: append `## Archived` at end-of-file with exactly one blank line above it (separating it from `## Current outcomes` content or any prior section), then move the outcome under it.
   e. Write the project file.
   f. ONLY after the project file write succeeds, delete `<state>/today.md` (cache invalidation). If the write fails (disk full, permission error, anything else), do NOT delete today.md — preserve the existing cached brief so the user is not left with neither a fresh edit nor a current pick.
8. On `edit`: ask "What should change about the diff?" — apply once, no further edits.
9. On `n`: log nothing, exit.
10. Confirm: `Applied. last_check_in → <today>. /needle to see how it affects today's pick.`

## Override flow (invoked by /needle-pick)

This flow is interactive-only — see `## Run mode`. It is never reached from cron because cron invokes only the brief-rendering path. The `<state>/overrides.jsonl` append in step 4 happens before user confirmation, but that's an interactive-mode write — cron never reaches step 4.

Output discipline still applies during this flow but in a different mode: emit only the prompts and confirmation messages literally as written in the steps below. No preamble before the first prompt; no postamble after the final confirmation; no narration of what you're doing internally. The user is having a conversation, not reading a transcript of your reasoning.

(Note: `overrides.jsonl` is a state file, not a registry file. Spec §7.5 explicitly permits writing it before the conversation begins — that is not a guardrail violation. Registry files are only `<state>/projects/*.md`.)

When `/needle-pick <project> [reason]` activates the engine:

1. If `<project>` doesn't exist as a registry slug:
   1a. Fuzzy-match against existing slugs. For each registered slug, count the minimum number of single-character edits (insert, delete, substitute) to transform `<project>` into the slug — that's the Levenshtein distance. Reject any slug with distance > 3.
   1b. If no slug has distance ≤ 3, emit: `No project named '<project>'. Registered projects: <list>.` and exit.
   1c. If one or more slugs have distance ≤ 3, emit: `No project named '<project>'. Did you mean '<closest-slug>'? Registered projects: <list>.` Exit. Do not auto-correct silently.
   1d. When listing registered projects, sort alphabetically by slug. Example output: `Registered projects: apex, book, vidya.`
2. Compute today's pick (without overriding) so we can log what the engine *would* have picked. Call this `picked_by_skill`. This is the full ranking pipeline's winner: parse registry → score outcomes → apply tiebreaks → pick.
3. Compute today's pick *for the user-named project* (highest-scoring outcome of theirs that passes filtering). Call this `overrode_to`. If the project has no candidate outcomes, emit: `<project> has no candidate outcomes today (all outcomes filtered out — blocked, no steps, weight 0, etc.). Override aborted. Run /needle-status <project> to see why.` Then exit. Do not write to overrides.jsonl, do not modify today.md.
4. Append a line to `<state>/overrides.jsonl`:
   ```json
   {"date":"<YYYY-MM-DD>","picked_by_skill":"<picked_project>/<picked_slug>","overrode_to":"<project>/<outcome_slug>","reason":"","edits_applied":[]}
   ```
   If `<state>/overrides.jsonl` doesn't exist, create it. Append the new JSON line followed by a newline. Always one JSON object per line, no trailing commas, no surrounding array wrapper. Each line must end with `\n` so subsequent appends concatenate cleanly.
5. Write the override briefing to `<state>/today.md`:
   5a. Use the `## Render the brief` section's full template above, with `<project>/<outcome>` (= `overrode_to` from step 3) as the winner.
   5b. Compute rationale flags against the overridden outcome's actual data: `steps_remaining`, `weight`, `has_recent_activity`, `due`/`days_until_due`. Use the same flag-firing rules as `## Render the brief`.
   5c. **Runners-up exclusion** (override-flow-specific): when generating the runners-up line, exclude `picked_by_skill` from the candidate set BEFORE applying `## Render the brief`'s "list up to 2" rule. This prevents the override briefing from suggesting the user un-override.
   5d. Edge case: when `picked_by_skill == overrode_to`, the exclusion in 5c is a no-op (the winner is already excluded by `## Render the brief`'s normal "list other candidates" rule). Render normally.
6. If the user invoked with `--silent`: detect `--silent` as a whitespace-bounded token in `$ARGUMENTS` — i.e. the literal string `--silent` must be preceded by start-of-string or whitespace AND followed by end-of-string or whitespace. The substring `--silent` inside a quoted reason (e.g. `/needle-pick apex "I'm not feeling --silent today"`) does NOT trigger the flag. The flag is position-independent within the unquoted-token stream — it can appear before, after, or interleaved with the project-slug and reason tokens. When present, after step 5: display the brief from today.md, do not ask the question, leave overrides.jsonl's `reason` field as empty string, exit. The reason field on the overrides.jsonl line stays as `"reason":""` — do not retroactively populate it.
7. Otherwise ask: `Switching today's pick to <project>. What makes it the better call right now?`

   If the user passed a free-text reason inline (e.g. `/needle-pick apex "demo Friday"`), skip this question and go directly to step 8 with the inline reason as the user's reply.
8. Parse the reason against §7.4 patterns (same allowed edit patterns as the Update flow's step 4). Propose **at most one** registry diff.

   Show the diff in the same format as Update flow's step 6 (filename + before → after). Then on a separate line show the score-impact estimate: `This would change <overrode_to>'s score from <Y:.2f> to <X:.2f>.` Use 2-decimal formatting (matching the runners-up line in `## Render the brief`). Do not show the picked_by_skill score for comparison — too noisy.

   After the score-impact line, append one of these clauses based on how X compares to `picked_by_skill_score` (the score the engine's actual pick would have today, computed as part of step 2):
   - If `X > picked_by_skill_score`: append ` (organic top pick)`.
   - If `X <= picked_by_skill_score`: append ` (still below <picked_by_skill> at <picked_by_skill_score:.2f>)`.

   Example outputs:
   - `This would change apex's score from 0.55 to 0.85. (organic top pick)`
   - `This would change book's score from 0.40 to 0.60. (still below apex at 0.75)`

   This clause replaces the older plan-body wording "This would have made `<project>` today's pick — score X vs Y" with concrete tokens that don't drift across LLM runs.

   `X` = the overrode_to outcome's score AFTER applying the proposed diff (recompute its score with the diff's effect on weight/due/etc.). `Y` = its score BEFORE the diff (i.e. the score from step 3). The diff is meant to elevate the project to organic top-pick status, so `X` should typically exceed `picked_by_skill`'s score. If `X` still doesn't exceed `picked_by_skill`'s score, that's worth noting — but the diff still applies if the user accepts.

   **If the proposed diff transitions the outcome out of candidacy** (status changes to `done` or `blocked: <reason>`, or the outcome moves to `## Archived`, or weight decreases to 0), the post-diff outcome fails the §6.1 filter and has no score. In that case, replace the score-impact line entirely with: `This would archive <overrode_to> — no future score.` (For status changes to `done`, use `mark <overrode_to> done` instead of `archive`.) Do not emit a numeric `score from … to …` line for these cases.

   After the diff + score-impact, ask `(y/edit/n)`. Parse the user's response with the same allowlists as Update flow's step 6:
   - **Apply** (`y`): `y`, `Y`, `yes` — go to step 9.
   - **Edit** (`edit`): `edit`, `e`, `EDIT` — ask `What should change about the diff?` and apply once, no further edits, then go to step 9 with the modified diff.
   - **Reject** (`n`): `n`, `N`, `no`, `nope` — go to step 10.
   - **Anything else**: re-prompt. Do not infer intent.
9. On `y`:
   9a. Apply the diff to the in-memory snapshot of the project file read in step 8.
   9b. Update `last_check_in: <today>` in ISO-8601 form (`YYYY-MM-DD`) on the project file (it's a registry edit, so this rule still applies — same as Update flow's step 7c).
   9c. If the diff moves an outcome to `## Archived` and the project file does not yet have a `## Archived` heading, append `## Archived` at end-of-file with one blank line above. (Same rule as Update flow step 7d.)
   9d. Write the project file.
   9e. Rewrite the corresponding overrides.jsonl line in place. Algorithm: read the entire `<state>/overrides.jsonl` file, find the line whose `date` field matches today's date (`<YYYY-MM-DD>`) AND whose `overrode_to` field matches the value from step 3, replace that line with an updated version (set `reason` to the user's reason — see JSON-escaping rule below; set `edits_applied` to `[{"file":"<slug>.md","change":"<terse summary>"}]`), and write the entire file back. Do not append a corrective line — the spec wants exactly one line per override-event.

   JSON escaping (per RFC 8259) for the `reason` field: `\\` for backslash, `\"` for double quote, `\n` for newline, `\t` for tab, `\r` for carriage return. The full jsonl line must be parseable line-by-line by a standard JSON parser.
   9f. Only after BOTH the project file write (9d) AND the jsonl rewrite (9e) succeed, delete `<state>/today.md`, invalidating the cached pick so `/needle` recomputes against the updated registry. If either 9d or 9e fails, the failure path's instructions (don't delete today.md) take precedence.
   9g. If the jsonl rewrite in 9e fails (disk full, permission error, anything else), do NOT proceed to 9f — preserve `<state>/today.md` so the user has a working pick. Emit: `[!] Override applied to <slug>.md but jsonl log update failed — please verify <state>/overrides.jsonl manually.` Exit. The project-file edit from 9d remains applied; the jsonl will show stale reason/edits, but drift detection's primary signal (date + overrode_to) is still recorded from step 4.
10. On `n`: update the corresponding overrides.jsonl line's `reason` field to the user's reason (verbatim, JSON-escaped). Leave `edits_applied` as `[]`. Do not delete today.md (the override briefing is still the authoritative pick for today).

Edge case: if `picked_by_skill == overrode_to` (i.e. the user picked the same project the engine would have picked), still proceed normally — log to overrides.jsonl, write today.md, ask for reason. The user may have a tuning intent even when not actually changing the pick.

## Status view (invoked by /needle-status)

Output discipline applies to this view in brief-rendering mode: emit only the rendered portfolio view, no preamble, no postamble, no narration. The first character is `#` (the H1). The Status view is informational — no diffs, no `(y/edit/n)` prompts, no state mutations.

When `/needle-status` activates the engine, render a portfolio view of every active project, plus callouts for stale projects, drift patterns, and recent cron failures. The view is read-only — do not modify any state file.

### Portfolio render template

Use this exact template:

```
# Move the Needle — Portfolio status (<YYYY-MM-DD today>)

Active projects: <count>

## <project-name> (weight <N>/5, last check-in <X>d ago)
- <outcome-title>: <status-keyword>, <steps_done>/<steps_total>
- <outcome-title>: <status-keyword>, <steps_done>/<steps_total>

## <next-project-name> (weight <N>/5, last check-in <X>d ago)
- <outcome-title>: <status-keyword>, <steps_done>/<steps_total>
```

Rules:
- Projects sorted by `weight` DESC, then by `slug` ASC for tied weights.
- Outcomes within a project: in source order (the order they appear in the project file under `## Current outcomes`).
- `<X>d` is calendar days. Use `staleness_days` per the staleness-nudge derivation below.
- Only ACTIVE projects (those with `project.status == "active"`); skip paused/archived projects.
- Outcomes from `## Archived` section are NOT listed.
- Filtered-out outcomes (status `blocked: <reason>`, weight 0, no steps and no due) ARE listed in this view — the status view shows everything; only the brief view filters.
- `<status-keyword>` is the outcome's parsed status: one of `in-progress`, `planned`, `done`, or `blocked: <reason>` (verbatim).
- The `<title>: <status-keyword>` colon-separator is presentational; if `<status-keyword>` is `blocked: <reason>`, the line will contain two colons (e.g. `Foo: blocked: legal review, 0/5`). Render verbatim — do NOT quote, escape, or substitute the inner colon.
- `<project-name>` is the project's `name` frontmatter field (not the slug). The H2 line uses the human-readable name.
- After all projects, emit the staleness nudge (below) if any, then drift detection (always-show variant for status view), then cron failure (below) if any.

Spacing: exactly one blank line between projects. Exactly one blank line before each callout block (staleness, drift, cron). End with a single trailing newline. No trailing blank lines.

### Staleness nudge (cross-reference with No clean pick fallback)

Compute `staleness_days` per project using the same per-project staleness-anchor rule as `## No clean pick`'s Stalest-project derivation block (code projects: `today - max(last_check_in, last_commit_date)`; non-code: `today - last_check_in`). **Do NOT apply that section's "stalest" selection or alphabetical tiebreak** — the status view emits a line for every project whose `staleness_days > stale_check_in_days`, sorted by slug ascending. The other section selects exactly one stalest project; this section selects all that exceed the threshold. For each project with `staleness_days > stale_check_in_days` (default 14, configurable in `<state>/config.yml` under `freshness.stale_check_in_days`), emit one line:

```
[!] <slug> last touched <N>d ago — /needle-update <slug>
```

List in slug-ascending order. Precede the block with one blank line (after the last project's outcomes). If zero stale projects, omit this section entirely (no header, no blank line).

**Independent format:** the brief renderer's `## Staleness nudge` does NOT apply to the Status view. This status-view format above is canonical for `/needle-status`.

### Recent cron failure detection

List `<state>/logs/refresh-*.log` files (these are written by `refresh.sh` — Task 16; pre-Task-16 they don't exist). If the directory or files don't exist, emit nothing. Otherwise pick the most recent file (by mtime). Read the last 5 lines. If they contain `[!]` or `error:` or `ERROR` or end with a non-zero exit code line (e.g. `claude -p exited 1`), emit:

```
[!] Most recent cron run had errors. See <state>/logs/<latest-filename>.
```

Precede with one blank line. If the most recent log shows a clean run, emit nothing.

### Empty registry

If `<state>/projects/` does not exist, is empty, or contains no `*.md` files, fall back to the same two-line empty-registry message used at the top of this file:

```
# Move the Needle — <YYYY-MM-DD today>

No projects registered yet. Run `/needle-add <path-or-name>` to add your first project.
```

### Edge case — laptop closed all Sunday

The drift line surfaces in `today.md` only on Sundays AND when a pattern is detected. If the user's laptop was closed all of Sunday (no cron run, no manual `/needle`), the Sunday tail line is missed for that week. The user can still see drift via `/needle-status` — which always emits the drift line when a pattern is detected, regardless of day-of-week. So the Sunday-gating in the brief renderer is best-effort; the canonical surface for drift patterns is the status view.

## Drift detection

**Day-of-week derivation.** Compute today's day-of-week with: `date -d <YYYY-MM-DD> +%u` (POSIX/Linux, returns 1=Monday through 7=Sunday) or `date -j -f %Y-%m-%d <YYYY-MM-DD> +%u` (BSD/macOS). Use the Bash tool. If the call fails, treat today as not-Sunday (i.e. don't include the drift line in today.md, but still include it in `/needle-status`). The Sunday check ONLY gates the brief-renderer's tail line — `/needle-status` always emits the drift line when a pattern is detected, regardless of day-of-week.

Drift detection is read-only. Read `<state>/overrides.jsonl` (it may not exist if the user has never used `/needle-pick`; in that case there's no drift to detect — emit nothing). Do not modify the file. Do not write to any state file from this section — the brief-renderer and status-view callers handle their own writes.

Algorithm:

1. Read `<state>/overrides.jsonl` line-by-line. Each line is a JSON object with at least `date`, `picked_by_skill`, and `overrode_to` fields. Skip blank lines and lines that fail to parse.
2. Filter to entries where `today - date <= 7` days (calendar days; `today` is the engine's current date).
3. Group by `picked_by_skill` (the project slug portion — split the value at `/` and take the part before the slash; e.g. `book/chapter-3-to-editor` → `book`). If `picked_by_skill` (or `overrode_to` in step 6) contains no `/`, treat the entire value as the slug — no outcome-shorthand recorded.
4. For each `picked_by_skill` project group, count the number of overrides in the last 7 days. If any single source project's count is `>= 3`, that project has a drift pattern.
5. From the projects that exceed the threshold:
   5a. The drifted project is the one with the highest override count.
   5b. If multiple projects tie for the highest count, break ties alphabetically by slug (ascending).
6. Compute the recommended-vs-picked counts for the drifted project (the slug from step 5; call it `D`):
   - `recommended_count` = count of last-7-days entries where `picked_by_skill`'s slug-part equals `D`. (Reads as: "the engine recommended `D` this many times and the user overrode away.")
   - `picked_count` = count of last-7-days entries where `overrode_to`'s slug-part equals `D`. (Reads as: "the user picked `D` this many times — this is asymmetric to `recommended_count`; for a project the user keeps avoiding, this will often be 0.")
7. Emit exactly one line:

```
(7-day pattern: <picked-project> recommended <X>x, picked <Y>x. Want to revisit weights? /needle-update <picked-project>)
```

   Where `<picked-project>` is the drifted project slug (the `picked_by_skill` source from step 5), `<X>` is `recommended_count`, and `<Y>` is `picked_count`.

Trigger gating:
- In the brief renderer (`## Render the brief`): include the drift line ONLY if today is Sunday AND a pattern was detected.
- In the status view (`## Status view`): always include the drift line when a pattern is detected, regardless of day-of-week.

If no project's count reaches the `>= 3` threshold, no drift pattern exists — emit no line.

## Why view (invoked by /needle-why)

**Output discipline note:** Unlike `/needle`, `/needle-update`, `/needle-pick`, `/needle-status`, this is the introspection command. Output discipline applies only to format (no preamble before the H1, no postamble after the last line, no code fences around the output). However, the BODY of this view is allowed and expected to be verbose — show every candidate's score components, every filtered outcome's reason, and the picked-line at top. The first character is still `#` (the H1).

**Format guardrails (the same first-character rule as the brief):**
- The very first character you emit MUST be `#` (U+0023, the H1 marker). Not a "Computed: ..." summary line, not "Here's the breakdown:", not "I parsed the registry...", not any other narration. If your first character is not `#`, the output is broken.
- No preamble before the H1. Do NOT emit a one-line summary "above the fold" — the picked-line directly under the H1 already serves that role.
- No postamble after the final line — no "Note: ...", no "Summary: ...", no explanation of what you did. The fixture compares bytes.
- No code fences (```` ``` ````) around the output. The view is raw markdown text emitted bare.
- No `★ Insight` callouts, no box-drawing characters (`─`, `━`, `│`, `┌`, `┐`, `└`, `┘`, `▎`, `▌`, `█`, `★`).
- The verbose-body permission applies ONLY to the per-candidate breakdown blocks and Filtered out section described below. It does NOT permit any narration outside those blocks.

Compute today's pick (same as `/needle`'s live path — parse the registry, score outcomes, apply tiebreaks) but render every candidate's score breakdown in full. The Why view is read-only: do not modify any state file (no today.md write, no overrides.jsonl, no project files). It is the trust/debug surface — show the math.

### Numeric formatting

**Numeric computation rules (Why view):**

1. Compute every factor and bonus from raw values:
   - `shipping_proximity = steps_done / max(steps_total, 1)`
   - `weight_factor = weight / 3`
   - `status_factor = 1.0` if status is `in-progress`, else `0.7` if `planned`
   - `momentum_bonus = 0.15` if recent activity, else `0.0`
   - `deadline_bonus = clamp((deadline_window_days - days_until_due) / deadline_window_days, 0, 1) × deadline_bonus_max` (or 0 if no due date)

2. Compute the composite score from raw values:
   `raw_score = (shipping_proximity × weight_factor × status_factor) + momentum_bonus + deadline_bonus`

3. Round each component to 2 decimals INDEPENDENTLY for display.

4. Round `raw_score` to 2 decimals INDEPENDENTLY for display — do NOT compute the displayed score from the displayed (already-rounded) components.

5. **Accept that displayed components may not arithmetically sum to the displayed score** due to rounding. The components are honest (rounded from raw); the score is honest (rounded from raw). They may differ in the second decimal by at most 0.01-0.02 in pathological cases. This is correct, not a bug.

Use standard half-to-even or half-up rounding (both yield identical results for fixture data here). No trailing-zero stripping. Examples: `0.55`, `0.40`, `0.00`, `1.00`.

### Header and picked-line

The first line is the H1:

```
# Move the Needle — Score breakdown (<YYYY-MM-DD today>)
```

Immediately after the H1 header line and ONE blank line, emit the picked-line:

```
Picked: <project-slug>/<outcome-title> (score <X.XX>)
```

Use `<project-slug>` (lowercase, hyphenated, as parsed), not the human-readable name. Use the full outcome title (no truncation, no shortening). Score is the winner's final composite score with 2-decimal formatting. Then ONE blank line, then the per-candidate breakdown begins.

### Per-candidate blocks

Iterate candidates in `score` descending order. Within ties, use the same tiebreak ordering as the live pick path (steps_remaining ASC, then activity recency, then due, then slug + outcome title alphabetical). Each candidate block follows this exact shape (preserve indentation):

```
### <project-slug>/<outcome-title>
    score:               <X.XX>
    shipping_proximity:  <X.XX> (<steps_done>/<steps_total>)
    weight_factor:       <X.XX> (weight <N>)
    status_factor:       <X.XX> (<status-keyword>)
    momentum_bonus:      <X.XX> (<reason>)
    deadline_bonus:      <X.XX> (<reason>)
    rationale:           <comma-separated flags>
```

The `### <project-slug>/<outcome-title>` H3 line is unindented; each labeled row is indented exactly 4 spaces. The label (including the colon) plus padding spaces fills exactly 21 characters before the value column — i.e. values align at offset 21 from the start of the label (column 26 from start of line, 1-indexed). Pad with spaces only — do not use tabs. Rows MUST appear in the exact order shown.

Separate consecutive candidate blocks with exactly one blank line. The H3 of the next candidate begins immediately after the blank line.

### Component parentheticals

- **`shipping_proximity:`** parenthetical: `(<steps_done>/<steps_total>)`. If `steps_total == 0` (an outcome with no steps but a `due` date), emit `(0/0)`.
- **`weight_factor:`** parenthetical: `(weight <N>)` — the project's raw weight integer.
- **`status_factor:`** parenthetical: `(<status-keyword>)` — `in-progress` or `planned` (the only two values that pass filtering).
- **`momentum_bonus:`** parenthetical: if non-zero, include `(active in last 7 days)` for code projects with recent commits, or `(checked in within last 7 days)` for non-code projects with recent `last_check_in`. If zero, include `(no recent activity)`. Always include a parenthetical for visibility.
- **`deadline_bonus:`** parenthetical: if `due` is set and `days_until_due >= 0`, emit `(due in <N> days)`. If `due` is set and `days_until_due < 0`, emit `(overdue by <abs(N)> days)`. If `due` is not set, emit `(no due date)`. If `due` is set but pressure clamps to 0 (i.e. `days_until_due > deadline_window_days`), emit `(due > <deadline_window_days> days out)`.

### Rationale flags row

The `rationale:` row lists the same flag set used by `## Render the brief`'s rationale assembly: `near_done`, `high_weight`, `recent_activity`, `imminent_deadline`. Show only the flags that fire (per the same fire conditions). Comma-separated, no spaces between commas. If no flags fire, show `(none)`. The rationale row is informational here — `## Render the brief`'s priority-drop and 3-flag cap rules do NOT apply to this row (Why view is debug, show all flags that fire, regardless of cap).

### Filtered out section

After the per-candidate blocks, emit ONE blank line, then the literal line `Filtered out:`, then ONE blank line, then per-outcome bullets using the middle-dot character `·` (U+00B7) with two-space indent:

```
Filtered out:

  · <project-slug>/<outcome-title>: <reason>
  · <project-slug>/<outcome-title>: <reason>
```

List in slug-ascending order (by project slug), then in source order (the order they appear under `## Current outcomes`) within the same project. The filter reasons should be specific:

- `project status: paused` (`project.status != "active"`)
- `project weight: 0` (`weight == 0`)
- `outcome status: blocked: <reason>` (verbatim — preserve the inner colon and reason text)
- `outcome status: done` (outcomes parked under `## Current outcomes` that are marked `done`)
- `no steps and no due date` (failed the §6.1 "at least one step OR a due date" requirement)
- `outcome under ## Archived` (mentioned for completeness; in practice the parser stops at `## Archived` so this won't fire)

If zero outcomes were filtered out, omit the `Filtered out:` section entirely (no header, no blank line, no list).

### No-candidates edge case

If the candidate list is empty after filtering (i.e. zero outcomes pass the §6.1 filter), replace the picked-line AND the per-candidate blocks with a single explanatory sentence:

```
# Move the Needle — Score breakdown (<YYYY-MM-DD today>)

No candidates today — every active outcome was filtered out. See the Filtered out: section below for reasons.
```

Then the standard `Filtered out:` section — except in this case it's REQUIRED (not optional), since it is the only signal of why nothing scored. Use the rules from the previous subsection (slug-ascending, source order within a project, specific reason strings).

When this case fires, do NOT emit the picked-line, do NOT emit any `### <project>/<outcome>` blocks. Skip directly from the H1 to the explanatory sentence to the `Filtered out:` section.

### Spacing summary

- One blank line between H1 and picked-line.
- One blank line between picked-line and the first candidate H3.
- One blank line between consecutive candidate blocks.
- One blank line between the last candidate block and `Filtered out:` (when present).
- One blank line between `Filtered out:` and the first bullet.
- Single trailing newline after the final bullet (or after the last candidate's `rationale:` row if Filtered out is omitted).

The brief ends with a single `\n` after the last non-blank line. No trailing blank lines, no postamble, no code fences.

## Setup flow (invoked by /needle-setup)

This flow is interactive-only — see `## Run mode`. It writes `<state>/config.yml`, copies refresh.sh, installs the plist. None of these happen from cron.

Output discipline applies to this flow in conversational mode: emit only the wizard prompts, status messages, and final confirmation. The wizard is interactive — it asks the user questions and reports the result. No preamble before the first prompt; no postamble after the final confirmation; no narration of internal reasoning. State-mutation actions (mkdir, file writes, launchctl invocations) happen via the Bash tool.

**Bash tool required.** This flow performs filesystem and launchctl operations. If invoked without Bash tool access (rare — `/needle-setup` is interactive, so Bash should be available), emit: `Setup flow requires Bash tool access — please run /needle-setup again with Bash enabled.` and exit.

When `/needle-setup` activates the engine:

1. Run `uname -s` via the Bash tool. Strip any trailing whitespace. If the result is not exactly `Darwin`, emit: `v1 supports macOS only. Linux/Windows are scaffolded for v2 — see plugin/scheduler/{linux,windows}/README-coming-soon.md.` Exit. Don't proceed to any subsequent step.

2. Check whether `<state>/config.yml` exists (where `<state>` is `$HOME/.claude/move-the-needle`). If it exists, ask: `Setup has run before (config.yml exists at <state>/config.yml). Re-run will rewrite config.yml and reinstall the launchd job with the new schedule. Re-run? (y/n)` and parse the response with the same y/edit/n allowlists as Update flow's step 6: `y`/`Y`/`yes` proceeds; `n`/`N`/`no`/`nope` exits with `Setup not re-run. Existing config preserved.`; anything else re-prompts. (No `edit` branch for this binary question.)

3. Ask: `Where do you keep your project repos? [default: $HOME/Desktop/Projects]` (substitute the literal `$HOME` value, e.g. `/Users/foo/Desktop/Projects`). Accept the default on empty input. After collecting the answer, verify the path exists via `test -d <path>`. If it doesn't exist, ask: `Path '<path>' doesn't exist. Create it? (y/n)` — on y, run `mkdir -p <path>`; on n, ask for a different path. Loop until the path exists.

4. Ask: `Cron run time — hour (0-23) [default 7]:` and parse as integer in [0, 23]. Re-prompt on invalid input. Then: `Cron run time — minute (0-59) [default 0]:` and parse as integer in [0, 59]. Re-prompt on invalid input.

5. Create the directory tree:

   ```bash
   mkdir -p "$HOME/.claude/move-the-needle/projects" "$HOME/.claude/move-the-needle/logs"
   ```

   `mkdir -p` is idempotent and won't error if the directories already exist (re-run case from step 2).

6. Write `<state>/config.yml` using this schema (replace `<projects_root>`, `<hour>`, `<minute>` with the user's answers):

   ```yaml
   ranking:
     tiebreak_window: 0.10
     momentum_bonus: 0.15
     deadline_window_days: 14
     deadline_bonus_max: 0.40
     confidence_floor: 0.40
     status_factor_planned: 0.7
   freshness:
     briefing_ttl_hours: 12
     stale_check_in_days: 14
   discovery:
     projects_root: <projects_root>
   schedule:
     hour: <hour>
     minute: <minute>
   ```

   **Handling existing config.yml (re-run case):** If `<state>/config.yml` does not exist (first-time setup), write the fresh schema directly via text-template substitution — substitute the user's `<projects_root>`, `<hour>`, `<minute>` into the schema above and write to disk. No round-trip needed.

   If `<state>/config.yml` already exists (re-run case), preserve any user-added top-level or nested keys that aren't in the schema above. Use this concrete approach:

   ```bash
   # Try Python+PyYAML for round-trip. If PyYAML is not installed, fall back.
   if python3 -c 'import yaml' 2>/dev/null; then
     python3 <<'PY' "$HOME/.claude/move-the-needle/config.yml" "<projects_root>" <hour> <minute>
   import sys, yaml, pathlib
   path = pathlib.Path(sys.argv[1])
   projects_root, hour, minute = sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
   with path.open() as f:
       existing = yaml.safe_load(f) or {}
   # Merge: schema defaults + user's overrides + user's extra keys
   schema = {
     'ranking': {'tiebreak_window': 0.10, 'momentum_bonus': 0.15,
                 'deadline_window_days': 14, 'deadline_bonus_max': 0.40,
                 'confidence_floor': 0.40, 'status_factor_planned': 0.7},
     'freshness': {'briefing_ttl_hours': 12, 'stale_check_in_days': 14},
     'discovery': {'projects_root': projects_root},
     'schedule': {'hour': hour, 'minute': minute},
   }
   # Deep-merge: schema as the floor, existing as overrides on top.
   def merge(a, b):
       for k, v in b.items():
           if isinstance(v, dict) and isinstance(a.get(k), dict):
               merge(a[k], v)
           else:
               a[k] = v
       return a
   # Start from schema, overlay existing (so existing user keys win, but new
   # schema keys still appear)
   merged = merge(dict(schema), existing)
   # Force the three user-answered values to the wizard's new answers (override
   # anything in existing config that conflicts)
   merged['discovery']['projects_root'] = projects_root
   merged['schedule']['hour'] = hour
   merged['schedule']['minute'] = minute
   with path.open('w') as f:
       yaml.safe_dump(merged, f, sort_keys=False, default_flow_style=False)
   PY
   else
     # PyYAML unavailable — fall back to backup-and-rewrite.
     cp "$HOME/.claude/move-the-needle/config.yml" "$HOME/.claude/move-the-needle/config.yml.bak-$(date +%s)"
     # Then write the fresh schema via text-template substitution (same as first-time path above).
     # Tell the user: "PyYAML not available; existing config.yml was backed up to <path>. Any custom keys you added need to be merged manually."
   fi
   ```

   The Python path preserves the user's custom keys cleanly. The fallback path (PyYAML missing) is informational, not catastrophic — the user is told exactly what happened and where the backup is.

7. Copy refresh.sh from the plugin source to the state directory. The plugin's path may vary depending on installation method (cache, marketplace, or dev symlink). Best practice: find refresh.sh via `dirname` of this SKILL.md's path:

   ```bash
   # The SKILL.md file lives at $PLUGIN_ROOT/skills/needle-engine/SKILL.md.
   # Compute $PLUGIN_ROOT relative to the running command's directory, OR rely on
   # the well-known installed location.

   SOURCE="$HOME/.claude/plugins/move-the-needle/scheduler/macos/refresh.sh"
   if [ ! -f "$SOURCE" ]; then
     SOURCE=$(find "$HOME/.claude/plugins" -name refresh.sh -path "*move-the-needle*macos*" -type f 2>/dev/null | head -1)
   fi
   if [ -z "$SOURCE" ] || [ ! -f "$SOURCE" ]; then
     echo 'Could not locate refresh.sh. Setup aborted.' >&2
     exit 1
   fi
   cp "$SOURCE" "$HOME/.claude/move-the-needle/refresh.sh"
   chmod +x "$HOME/.claude/move-the-needle/refresh.sh"
   ```

   Verify the copy succeeded and the exec bit is set.

8. Render the plist from the template at the same plugin location:

   ```bash
   TEMPLATE="$(dirname "$SOURCE")/plist.template"  # same directory as refresh.sh
   PLIST="$HOME/Library/LaunchAgents/com.move-the-needle.morning.plist"
   mkdir -p "$HOME/Library/LaunchAgents"
   sed -e "s|{{HOME}}|$HOME|g" \
       -e "s|{{SCHEDULE_HOUR}}|<hour>|g" \
       -e "s|{{SCHEDULE_MINUTE}}|<minute>|g" \
       "$TEMPLATE" > "$PLIST"
   ```

   Verify the rendered plist with `plutil -lint "$PLIST"`. If lint fails, emit the lint output and exit.

9. Bootstrap the launchd job:

   ```bash
   # Tear down any pre-existing instance (idempotent — won't error if absent)
   launchctl bootout "gui/$UID/com.move-the-needle.morning" 2>/dev/null || true

   # Bootstrap the new plist
   if ! launchctl bootstrap "gui/$UID" "$PLIST"; then
     echo 'launchctl bootstrap failed. Check the plist and try again. Setup aborted at step 9.' >&2
     exit 1
   fi

   # Verify with a print
   launchctl print "gui/$UID/com.move-the-needle.morning" | head -20 || true
   ```

   The `head -20` output is informational — show it to the user as confirmation. The `|| true` is unconditional defense against SIGPIPE: if `head` closes the pipe before `launchctl print` finishes writing, the failed-pipe exit code would otherwise interact with `set -euo pipefail` (if the LLM has wrapped this in a strict-mode script) and abort the wizard.

10. Run a dry-run of refresh.sh:

    ```bash
    bash "$HOME/.claude/move-the-needle/refresh.sh"
    ```

    Note: refresh.sh exits 0 silently if the projects directory is empty (which it will be on first-time setup). That's expected — surface the exit code:

    ```bash
    rc=$?
    if [ "$rc" -eq 0 ]; then
      echo 'Dry-run completed (exit 0). Empty registry is expected on first setup; today.md will be created after /needle-add.'
    else
      echo "Dry-run failed (exit $rc). Check the log at $HOME/.claude/move-the-needle/logs/refresh-$(date +%F).log." >&2
    fi
    ```

11. Emit: `Setup complete. Run /needle-add <path-or-name> to register your first project.` Exit successfully.

## Uninstall flow (invoked by /needle-uninstall)

This flow is interactive-only — see `## Run mode`.

Output discipline applies to this flow in conversational mode: emit only the confirmation question for state deletion, the operation status messages, and the final confirmation. No preamble before the first output; no postamble after the final confirmation; no narration of internal reasoning. Filesystem and launchctl operations happen via the Bash tool.

**Bash tool required** (launchctl, rm). If invoked without Bash tool access, emit `Uninstall flow requires Bash tool access — please run /needle-uninstall again with Bash enabled.` and exit.

When `/needle-uninstall` activates the engine:

1. Run `launchctl bootout 'gui/$UID/com.move-the-needle.morning' 2>/dev/null || true`. This tears down any running launchd instance. The `|| true` swallows the non-zero exit code if no such service is loaded (e.g. fresh install never ran, or already uninstalled). The `2>/dev/null` swallows stderr too. Always succeed.

2. Run `rm -f "$HOME/Library/LaunchAgents/com.move-the-needle.morning.plist"`. The `-f` flag swallows the not-found error. Always succeed.

3. Determine `<state>` (= `$HOME/.claude/move-the-needle` — do NOT honor `STATE` env var here; uninstall is always about the canonical user-level state directory). Then ask: `Also delete state directory at <state> (projects, override log, today.md, logs)? (y/n)`. **Default is `n`** — i.e. if the user just presses Enter or types something ambiguous, treat as `n` and preserve state. Parse with allowlists: `y`/`Y`/`yes` proceeds to step 4; `n`/`N`/`no`/`nope` (or empty/ambiguous) skips to step 5.

4. On `y` from step 3: run `rm -rf "$HOME/.claude/move-the-needle"`. **Safety check before executing:** verify the path resolves to exactly `$HOME/.claude/move-the-needle` (no symlink resolution surprises, no shell-expansion to `/`). Use `realpath` if available, else trust `$HOME` as canonical. If the resolved path is not `$HOME/.claude/move-the-needle` (or a direct child of `.claude/`), emit `Refusing to delete unexpected path: <resolved>. Manual cleanup required.` and skip to step 5 without deleting.

5. Emit: `Uninstalled. Plugin source at \`~/.claude/plugins/move-the-needle\` is untouched — remove with \`/plugin remove move-the-needle\` if desired.` Exit successfully.
