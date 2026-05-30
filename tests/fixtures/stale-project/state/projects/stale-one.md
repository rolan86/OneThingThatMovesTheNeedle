---
name: Stale One
slug: stale-one
root: null
type: non-code
status: active
weight: 2
north_star: "Eventually finish the side initiative"
created: 2026-03-15
last_check_in: 2026-05-08
---

## Current outcomes

- [ ] **Pick a vendor for analytics** (in-progress)
  - [x] Survey market
  - [ ] Score top three
  - [ ] Make the call

## Notes

Stale-project fixture. `stale-one` is the first STALE non-code project.
last_check_in = 2026-05-08 → 21 days before today (2026-05-29) → stale.

Score breakdown (today = 2026-05-29):
  shipping_proximity = 1/3 ≈ 0.333
  weight_factor      = 2/3 ≈ 0.667
  status_factor      = 1.0 (in-progress)
  base               = 0.333 × 0.667 × 1.0 ≈ 0.222
  momentum_bonus     = 0 (last_check_in 21 days ago, outside 7-day window)
  deadline_bonus     = 0 (no due date)
  score              ≈ 0.22

steps_remaining = 2. score 0.22 is below confidence_floor 0.40, but `active`
clears the floor at 0.82 so the No-clean-pick fallback does NOT fire.
stale-one is a runner-up AND appears in the staleness nudge above the pick.

**Staleness nudge ordering:** stale-one and stale-two both have
staleness_days = 21 (same last_check_in date). Tiebreak by slug ascending
→ stale-one comes first.

**Date-locked fixture caveat:** last_check_in 2026-05-08 → 21 days stale
on today's run-date (2026-05-29). After a few days of drift the count
becomes 22d, 23d, etc. but the project stays well past the 14-day
threshold for the foreseeable test window, so the nudge still fires.
The `<N>d` digits will drift across re-runs.
