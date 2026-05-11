---
name: needle-update
description: Refresh a project's state in the move-the-needle registry through guided conversation. Optionally takes a project slug; if omitted, picks the project most needing a check-in. Invokes the needle-engine skill's update flow.
argument-hint: project slug (optional)
---

If `$HOME/.claude/move-the-needle/config.yml` does not exist, emit `move-the-needle isn't set up yet. Run /needle-setup.` and exit. Do not proceed with the rest of this command.

Invoke the needle-engine skill to run its update flow on the project named in $ARGUMENTS (or the stalest active project if no argument was provided).
