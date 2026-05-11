---
name: needle-pick
description: Override today's move-the-needle pick. Asks why and may propose a registry edit (capped at 1 diff). Pass --silent to skip the conversation, or provide a reason inline.
argument-hint: <project-slug> [reason | --silent]
---

If `$HOME/.claude/move-the-needle/config.yml` does not exist, emit `move-the-needle isn't set up yet. Run /needle-setup.` and exit. Do not proceed with the rest of this command.

Invoke the needle-engine skill's override flow with arguments: $ARGUMENTS.
