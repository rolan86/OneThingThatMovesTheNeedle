---
name: Stale Two
slug: stale-two
root: null
type: non-code
status: active
weight: 1
north_star: "Quiet project that hasn't moved in a while"
created: 2026-02-20
last_check_in: 2026-05-08
---

## Current outcomes

- [ ] **Refresh the proposal doc** (in-progress)
  - [x] Pull old draft
  - [ ] Update numbers
  - [ ] Re-circulate

## Notes

Stale-project fixture. `stale-two` is the second STALE non-code project.
last_check_in = 2026-05-08 → 21 days before today (2026-05-29) → stale.

Score breakdown (today = 2026-05-29):
  shipping_proximity = 1/3 ≈ 0.333
  weight_factor      = 1/3 ≈ 0.333
  status_factor      = 1.0 (in-progress)
  base               = 0.333 × 0.333 × 1.0 ≈ 0.111
  momentum_bonus     = 0 (last_check_in 21 days ago, outside 7-day window)
  deadline_bonus     = 0 (no due date)
  score              ≈ 0.11

steps_remaining = 2. score 0.11 is below confidence_floor 0.40, but `active`
clears the floor at 0.82 so the No-clean-pick fallback does NOT fire.
stale-two is a runner-up AND appears in the staleness nudge above the pick.

**Judgment call vs. handoff spec:** the Task 22 handoff suggested making
stale-two a `type: code` project with a non-existent root, to exercise
both the missing-root code path AND the staleness nudge in one fixture.
We made it non-code here because a code project with a missing root
appends `[!] <slug>: ... ` to the errors list, forcing an
`[!] errors: 1 — see /needle-status` line into the brief. That extra
moving part hurts byte-stability of expected.md without adding coverage
we don't already have — the `missing-root` fixture exercises the
code-with-missing-root path (and now also exercises the staleness nudge
for it, see that fixture's expected.md).

**Staleness nudge ordering:** stale-one comes before stale-two
(both have staleness_days = 21; tiebreak by slug ascending).

**Date-locked fixture caveat:** same as stale-one — staleness stays
well past the 14-day threshold across the test window; the `<N>d`
digits drift across re-runs.
