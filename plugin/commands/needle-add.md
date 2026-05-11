---
name: needle-add
description: Register a new project (code or non-code) into the move-the-needle registry. Interactive — prompts for name, root path (or null for non-code), north-star, weight, and a first outcome. Writes a new file under $HOME/.claude/move-the-needle/projects/<slug>.md. Use /needle-update to modify an existing project.
---

If `$HOME/.claude/move-the-needle/config.yml` does not exist, emit `move-the-needle isn't set up yet. Run /needle-setup.` and exit. Do not proceed with the rest of this command.

Guide the user through registering a project:

1. Ask for the project **name** (display name, e.g. "APEX" or "Book draft"). Derive a `slug` (lowercase, hyphens, no special chars) and confirm. If the derived slug is empty after normalization or already exists in `$HOME/.claude/move-the-needle/projects/`, ask the user to supply one explicitly.
2. Ask whether the project is **code or non-code**.
3. If code: ask for the **root path** (absolute filesystem path to the project's git repo). Verify it exists and is a git repository (`git -C <path> rev-parse`). If not, warn and ask again.
4. If non-code: set `root: null`, `type: non-code`.
5. Ask for the **north-star** — one sentence describing what success looks like.
6. Ask for the **weight** (1–5, default 3). Explain: "1 = back-burner, 5 = top priority."
7. Ask whether to add an **initial outcome**. If yes, prompt for outcome title, status (in-progress/planned — defaults to in-progress; blocked/done are reached later via /needle-update), optional due date, and 1–5 step descriptions (one per line).
8. Compose the project file:
   - Set `status: active`.
   - Set `created` and `last_check_in` to today's date in `YYYY-MM-DD` form.
   - Use the format in spec §5.1.

   Write the file to `$HOME/.claude/move-the-needle/projects/<slug>.md`.
9. Confirm: `Registered <name> (<slug>). Run /needle to see today's pick.`

Do not overwrite an existing `<slug>.md` — if one exists, ask the user to choose a different name or run `/needle-update <slug>` instead.
