---
name: Active
slug: active
root: null
type: non-code
status: active
weight: 3
north_star: "Keep momentum on the active workstream"
created: 2026-04-15
last_check_in: 2026-05-27
---

## Current outcomes

- [ ] **Wrap launch retro** (in-progress)
  - [x] Collect team feedback
  - [x] Draft action items
  - [ ] Share with stakeholders

## Notes

Stale-project fixture. `active` is the FRESH winner — last_check_in 2 days before
today (2026-05-29). Has has_recent_activity = true → momentum_bonus = 0.15.

Score breakdown (today = 2026-05-29):
  shipping_proximity = 2/3 ≈ 0.667
  weight_factor      = 3/3 = 1.0
  status_factor      = 1.0 (in-progress)
  base               = 0.667 × 1.0 × 1.0 = 0.667
  momentum_bonus     = 0.15 (last_check_in 2 days ago, inside 7-day window)
  deadline_bonus     = 0 (no due date)
  score              ≈ 0.82

steps_remaining = 1. Rationale flags that fire: near_done, recent_activity
(weight 3 is below the high_weight threshold of 4; no due date → no
imminent_deadline).

This project is NOT stale (last_check_in = 2 days ago, well under
stale_check_in_days = 14), so it does NOT appear in the staleness nudge.

**Date-locked fixture caveat:** scores computed for today = 2026-05-29.
`recent_activity` depends on today - last_check_in < 7 days. last_check_in
is pinned at 2026-05-27 — after ~5 days of drift the momentum bonus
disappears and the score drops to ~0.67. The pick is unchanged (active
still wins by a wide margin over stale-one and stale-two), but the
rationale string loses the `recent_activity` clause.
