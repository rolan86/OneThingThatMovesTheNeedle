---
name: Valid
slug: valid
root: null
type: non-code
status: active
weight: 3
north_star: "Sample valid project for malformed-yaml fixture"
created: 2026-04-01
last_check_in: 2026-04-01
---

## Current outcomes

- [ ] **Wrap up the quarterly review** (in-progress)
  - [x] Collect numbers from each team
  - [x] Draft executive summary
  - [ ] Share with leadership

## Notes

malformed-yaml fixture, valid sibling. Date-stable: `last_check_in: 2026-04-01` is far past
the 7-day momentum window from any plausible run-date, so `has_recent_activity = false` and
`momentum_bonus = 0`. No `due` date, so `deadline_bonus = 0`. Only the `near_done` rationale
flag fires.

Score breakdown:
  shipping_proximity = 2/3 ≈ 0.667
  weight_factor      = 3/3 = 1.0
  status_factor      = 1.0 (in-progress)
  base               = 0.667 × 1.0 × 1.0 = 0.667
  momentum_bonus     = 0
  deadline_bonus     = 0
  score              = 0.667

steps_remaining = 1.
