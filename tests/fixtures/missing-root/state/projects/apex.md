---
name: APEX
slug: apex
root: /tmp/missing-root-fixture-target-does-not-exist
type: code
status: active
weight: 3
north_star: "Ship something, somehow — repo went missing"
created: 2026-04-01
last_check_in: 2026-04-01
---

## Current outcomes

- [ ] **OAuth flow live in production** (in-progress)
  - [x] Provider integration scaffolded
  - [x] Token refresh logic
  - [x] Error states UI
  - [ ] E2E tests on staging
  - [ ] Promote to prod

## Notes

missing-root fixture. The `root` path `/tmp/missing-root-fixture-target-does-not-exist`
is guaranteed not to exist on disk. Per SKILL.md `## Live signals (momentum)`:

> If the command fails (non-zero exit — e.g. not a repo, path doesn't exist, permission
> error), set `has_recent_activity = false` (no momentum bonus) and append a warning to
> the run's `errors` list, e.g. `[!] apex: root path /path/to/x is not a git repo —
> momentum_bonus = 0`. Do NOT fall back to the non-code formula.

Expected behavior: brief picks apex's OAuth outcome (it's the only candidate), with the
errors line `[!] errors: 1 — see /needle-status` appended. The detailed per-project
warning lives in the `errors` list and surfaces via `/needle-status`, not in the brief.

This fixture is date-stable: no `due` date, `last_check_in: 2026-04-01` is far past
the 7-day momentum window from any plausible run-date (and momentum is forced to 0
by the missing-root branch anyway). Only the `near_done` rationale flag fires.

Score breakdown:
  shipping_proximity = 3/5 = 0.60
  weight_factor      = 3/3 = 1.0
  status_factor      = 1.0 (in-progress)
  base               = 0.60 × 1.0 × 1.0 = 0.60
  momentum_bonus     = 0 (git failed: missing root)
  deadline_bonus     = 0 (no due date)
  score              = 0.60 (well above the 0.40 confidence_floor)

steps_remaining = 2.
