---
name: needle-update
description: Refresh a project's state in the move-the-needle registry through guided conversation. Optionally takes a project slug; if omitted, picks the project most needing a check-in. Invokes the needle-engine skill's update flow.
argument-hint: project slug (optional)
---

Invoke the needle-engine skill to run its update flow on the project named in $ARGUMENTS (or the stalest active project if no argument was provided).
