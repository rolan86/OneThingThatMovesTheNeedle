---
name: needle
description: Show today's move-the-needle pick. Reads cached today.md if fresh; otherwise computes live via the needle-engine skill.
---

Read `$HOME/.claude/move-the-needle/today.md` if it exists. If it has a header line of the form `# Move the Needle — YYYY-MM-DD` matching today's date, and the file's mtime is within 12 hours, display the contents and exit.

Otherwise, invoke the needle-engine skill to compute today's pick and write the result to `$HOME/.claude/move-the-needle/today.md`. Then display.
