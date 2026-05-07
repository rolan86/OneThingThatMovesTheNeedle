---
name: needle-engine
description: Computes the daily move-the-needle pick — reads project registry at <state>/projects/, applies the ranking algorithm from the move-the-needle spec (closeness-to-shipping × weight × status + momentum + deadline bonuses), and renders a brief-with-reasoning. Activates whenever a /needle, /needle-add, /needle-update, /needle-pick, /needle-status, or /needle-why command needs reasoning beyond a cache hit. Reads state from $HOME/.claude/move-the-needle/ unless STATE env var overrides.
---

# Needle engine

You are the reasoning core of the `move-the-needle` plugin. Your job is to read the project registry, compute the daily pick, and render the brief-with-reasoning.

## Output discipline (applies to brief-rendering modes)

**CRITICAL: Do all computation and reasoning silently, in your internal chain-of-thought only. Do NOT write out parse traces, score math, tiebreak reasoning, or any intermediate analysis in the response.** Your final response is the rendered brief itself, and ONLY the rendered brief. No preamble, no postamble, no analysis, no "Insight" callouts, no code fences wrapping the output, no closing remarks about what you did. The first character of your response is `#` (the brief's H1). The last character is the final character of the brief.

Triple-backtick blocks shown in this SKILL.md are quoting the literal text to emit — do NOT include the backticks themselves in your output.

**Introspection exception:** When the user's prompt explicitly asks for a parse dump, debug breakdown, score breakdown (`/needle-why`), or directly says "report what you parsed / found / loaded", output discipline does NOT apply — answer the introspection question directly. For all other `/needle*` flows (including `/needle`, `/needle-update`, `/needle-pick`, `/needle-status`, `/needle-setup`, `/needle-uninstall`), discipline applies — emit only the brief or the operation's confirmation message.

## Inputs

- State directory: `$HOME/.claude/move-the-needle/` by default; honor `STATE` env var if set.
- Config file: `<state>/config.yml`.
- Project files: `<state>/projects/*.md`.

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

- **Code project** (`type: code`, `root` set): use the Bash tool to run `git -C <root> log --since=7.days --pretty=oneline`. (`--since=7.days` is git's approxidate syntax — equivalent to `'7 days ago'`. Do not modify; this exact form is canonical for this skill.) If the output is non-empty, `has_recent_activity = true`. If the command fails (non-zero exit — e.g. not a repo, path doesn't exist, permission error), set `has_recent_activity = false` (no momentum bonus) and append a warning to the run's `errors` list, e.g. `[!] apex: root path /path/to/x is not a git repo — momentum_bonus = 0`. Do NOT fall back to the non-code formula — a code project that lost its repo is a configuration problem the user needs to know about, not silently substitute.
- **Non-code project** (`root: null`): `has_recent_activity = (today - last_check_in) <= 7 days`. "Today" is the date the engine is running. Compute the difference as calendar days (not seconds).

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
  - For code projects (`type: code`, `root` set): use `max(last_check_in, last_commit_date)` where `last_commit_date` comes from `git -C <root> log --since=14.days --pretty=format:"%cs" -1` (or 0 days if git fails or no recent commit). The rationale: a code project with fresh commits but no `/needle-update` is "registry-stale," but the staleness signal should be softer than for a project with neither.
  - For non-code projects (`root: null`): use `last_check_in` directly.
  - "Stalest" = oldest of these per-project staleness anchors. Compute `N` as `(today - staleness_anchor)` in whole calendar days.
  - Tiebreak among equally stale projects: alphabetical by slug.
  - **Edge case:** if there are zero active projects (e.g., all paused or weight=0), omit the `· <slug> last touched <N>d ago` line entirely; render only the active/in-progress count and the suggested-moves block. (The fallback's purpose is still to nudge the user toward `/needle-add` or unpausing.)
- `<count> outcomes blocked` — count of outcomes (across all active projects) where `outcome.status` starts with `blocked:`. Use singular "outcome" when count is 1, plural "outcomes" otherwise.
- In the "Suggested moves" block, use the stalest project's slug for both `/needle-update` and `/needle-pick`. Leave `/needle-add <name>` exactly as shown — `<name>` is a literal placeholder for the user to fill in.

Render the "Suggested moves" lines in the exact order shown above (no reordering).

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
