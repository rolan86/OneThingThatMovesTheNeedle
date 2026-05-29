---
name: Book Draft
slug: book-draft
root: null
type: non-code
status: active
weight: 4
north_star: "Finish the manuscript and hand it off to the editor"
created: 2026-04-01
last_check_in: 2026-05-28
---

## Current outcomes

- [ ] **Chapter 5 to editor** (in-progress)
  - [x] Self-edit pass
  - [x] Beta-reader notes incorporated
  - [ ] Send to editor

## Notes

Mixed code + non-code fixture. book-draft is the **non-code, recent-activity** project.
last_check_in = 2026-05-28 is 1 day before today (2026-05-29) → has_recent_activity = true.
weight = 4 → high_weight rationale flag fires.

Score breakdown (today = 2026-05-29):
  shipping_proximity = 2/3 ≈ 0.667
  weight_factor      = 4/3 ≈ 1.333
  status_factor      = 1.0 (in-progress)
  base               = 0.667 × 1.333 × 1.0 ≈ 0.889
  momentum_bonus     = 0.15 (last_check_in 1 day ago, inside 7-day window)
  deadline_bonus     = 0 (no due date)
  score              ≈ 1.04 (unbounded — SKILL.md says "do not normalize")

steps_remaining = 1 → near_done = "1 step from done".

Predicted winner: highest score (1.04) beats apex (0.75) and vidya (0.56) by > tiebreak_window,
so no tiebreak. Rationale flags that fire: near_done, high_weight, recent_activity (3 — at cap).

**Date-locked fixture caveat:** scores computed for today = 2026-05-29. `recent_activity`
depends on today - last_check_in < 7 days. After ~7 days the bonus disappears and apex
takes the top spot. Task 23 to address with fixed-clock injection.
