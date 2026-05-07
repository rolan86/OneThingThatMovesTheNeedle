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
