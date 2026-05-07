---
name: Launch
slug: launch
root: null
type: non-code
status: active
weight: 3
north_star: "Hit the launch milestone"
created: 2026-04-27
last_check_in: 2026-04-27
---

## Current outcomes

- [ ] **Final launch checklist** (in-progress, due 2026-05-10)
  - [x] Finalize landing page copy
  - [ ] Record demo video
  - [ ] Send launch announcement email
  - [ ] Post to product communities

## Notes

Deadline-pressure fixture. Today = 2026-05-07; due = 2026-05-10 (3 days out).
last_check_in = 2026-04-27 (10 days ago) → has_recent_activity = false → momentum_bonus = 0.

Score breakdown:
  shipping_proximity = 1/4 = 0.25
  weight_factor      = 3/3 = 1.0
  status_factor      = 1.0 (in-progress)
  base               = 0.25 × 1.0 × 1.0 = 0.25
  momentum_bonus     = 0 (last_check_in 10 days ago, outside 7-day window)
  days_until_due     = 3
  raw_pressure       = (14 - 3) / 14 = 11/14 ≈ 0.786
  pressure           = clamp(0.786, 0, 1) = 0.786
  deadline_bonus     = 0.786 × 0.40 ≈ 0.314
  score              = 0.25 + 0 + 0.314 = 0.564

This fixture is date-locked to `today = 2026-05-07`. Re-running on a different date will produce a different `days_until_due` and a different score. (See Task 21/23 follow-up: the test harness needs a fixed-clock injection or relative-date generation.)
