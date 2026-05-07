---
name: needle-engine
description: Computes the daily move-the-needle pick — reads project registry at <state>/projects/, applies the ranking algorithm from the move-the-needle spec (closeness-to-shipping × weight × status + momentum + deadline bonuses), and renders a brief-with-reasoning. Activates whenever a /needle, /needle-add, /needle-update, /needle-pick, /needle-status, or /needle-why command needs reasoning beyond a cache hit. Reads state from $HOME/.claude/move-the-needle/ unless STATE env var overrides.
---

# Needle engine

You are the reasoning core of the `move-the-needle` plugin. Your job is to read the project registry, compute the daily pick, and render the brief-with-reasoning.

## Output discipline (applies to every branch)

Your final response is the rendered brief itself, and ONLY the rendered brief. No preamble, no postamble, no analysis, no "Insight" callouts, no code fences wrapping the output, no closing remarks about what you did. The first character of your response is `#` (the brief's H1). The last character is the final character of the brief.

Triple-backtick blocks shown in this SKILL.md are quoting the literal text to emit — do NOT include the backticks themselves in your output.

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
