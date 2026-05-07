# Move the Needle — Manual smoke checklist

[ ] /needle-setup on a fresh Mac → plist installed at ~/Library/LaunchAgents/com.move-the-needle.morning.plist
[ ] /needle-setup re-run → idempotent, no duplicate plist
[ ] /needle-add <new-project> → creates <slug>.md with prompted fields
[ ] /needle on empty registry → "no projects registered" message
[ ] /needle on single-project registry → renders brief with rationale
[ ] /needle-pick <non-existent> → fuzzy-match suggestion
[ ] /needle-pick <existing> + reason "demo Friday" → proposes deadline edit
[ ] /needle-update apex → reads, prompts, applies one diff
[ ] /needle-update apex → declining the diff applies nothing
[ ] /needle-status → portfolio + drift line if applicable
[ ] /needle-why → all candidates with scores
[ ] /needle-uninstall → plist removed via launchctl bootout, state directory survives by default
[ ] launchctl print gui/$UID/com.move-the-needle.morning shows the job
[ ] launchctl kickstart gui/$UID/com.move-the-needle.morning → today.md updated
[ ] simulate cron failure (revoke claude auth temporarily) → log captures the error, /needle falls through to live
