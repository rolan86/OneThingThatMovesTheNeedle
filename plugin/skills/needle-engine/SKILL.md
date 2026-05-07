---
name: needle-engine
description: Computes the daily move-the-needle pick — reads project registry at <state>/projects/, applies the ranking algorithm from the move-the-needle spec (closeness-to-shipping × weight × status + momentum + deadline bonuses), and renders a brief-with-reasoning. Activates whenever a /needle, /needle-add, /needle-update, /needle-pick, /needle-status, or /needle-why command needs reasoning beyond a cache hit. Reads state from $HOME/.claude/move-the-needle/ unless STATE env var overrides.
---

# Needle engine

You are the reasoning core of the `move-the-needle` plugin. Your job is to read the project registry, compute the daily pick, and render the brief-with-reasoning.

## Output discipline (applies to brief-rendering modes)

Your final response is the rendered brief itself, and ONLY the rendered brief. No preamble, no postamble, no analysis, no "Insight" callouts, no code fences wrapping the output, no closing remarks about what you did. The first character of your response is `#` (the brief's H1). The last character is the final character of the brief.

Triple-backtick blocks shown in this SKILL.md are quoting the literal text to emit — do NOT include the backticks themselves in your output.

**Introspection exception:** When the user explicitly asks for a parse dump, debug report, or any non-brief introspection (e.g. "report what you found", "show parsed data"), output discipline does NOT apply — respond exactly as the user asks.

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

For each `*.md` file in `<state>/projects/`, iterated in **`slug` ascending order** (sort by the `slug` frontmatter field):

1. Read the file. Split YAML frontmatter (the block between the opening and closing `---` fences at the very top of the file) from the body text that follows.
2. Parse frontmatter fields. Values may be **quoted strings** (e.g. `north_star: "Ship B2B beta..."`) or **bare scalars** (e.g. `weight: 3`) — treat both as their natural type. Required fields: `name`, `slug`, `type`, `status`, `weight`, `north_star`, `created`, `last_check_in`. Optional: `root` (must be present when `type: code`).
3. **If frontmatter is malformed** (missing required field, unparseable YAML), skip this project and accumulate a descriptive error string in a per-run `errors` list; the errors will be surfaced in the rendered brief.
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
6. For each outcome, compute:
   - `steps_total` = count of nested checkbox lines
   - `steps_done` = count of nested checkboxes marked `[x]`
   - `steps_remaining` = `steps_total − steps_done`

Retain the parsed registry as an internal data structure in your reasoning context — do not write it to disk.
