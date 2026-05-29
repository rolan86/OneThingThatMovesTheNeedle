---
name: Vidya
slug: vidya
root: null
type: non-code
status: active
weight: 5
north_star: "Build the learning library to 50 published lessons"
created: 2026-03-01
last_check_in: 2026-04-29
---

## Current outcomes

- [ ] **Lesson 12 published** (in-progress)
  - [x] Outline approved
  - [ ] Record screencast
  - [ ] Publish to site

## Notes

Mixed code + non-code fixture. vidya is the **non-code, stale-check-in** project.
last_check_in = 2026-04-29 is 30 days before today (2026-05-29) → has_recent_activity = false →
momentum_bonus = 0. Demonstrates "high weight alone doesn't beat momentum".

Score breakdown (today = 2026-05-29):
  shipping_proximity = 1/3 ≈ 0.333
  weight_factor      = 5/3 ≈ 1.667
  status_factor      = 1.0 (in-progress)
  base               = 0.333 × 1.667 × 1.0 ≈ 0.556
  momentum_bonus     = 0 (last_check_in 30 days ago, outside 7-day window)
  deadline_bonus     = 0 (no due date)
  score              ≈ 0.56

steps_remaining = 2.

**Date-locked fixture caveat:** scores computed for today = 2026-05-29. `recent_activity`
depends on today - last_check_in < 7 days; with last_check_in pinned to 2026-04-29 this
remains stale across the foreseeable test window. Task 23 to address with fixed-clock
injection.
