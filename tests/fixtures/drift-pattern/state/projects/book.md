---
name: Book
slug: book
root: null
type: non-code
status: active
weight: 3
north_star: "Finish the manuscript and hand it off to the editor"
created: 2026-04-01
last_check_in: 2026-05-04
---

## Current outcomes

- [ ] **Chapter 3 to editor** (in-progress)
  - [x] Outline
  - [x] First draft
  - [ ] Self-edit pass
  - [ ] Send to editor

- [ ] **Chapter 4 outline** (planned)
  - [ ] Brainstorm beats
  - [ ] Draft outline

## Notes

Drift-pattern fixture. Book is the project the engine keeps recommending
(picked_by_skill in overrides.jsonl) but the user keeps overriding away from.
The 5 overrides in overrides.jsonl all have `picked_by_skill: book/chapter-3-to-editor`
and `overrode_to: apex/...`, producing a drift line of:
`(7-day pattern: book recommended 5x, picked 0x. Want to revisit weights? /needle-update book)`

last_check_in = 2026-05-04 (5 days before today = 2026-05-09 → staleness_days = 5).
weight = 3 → sorts second in the portfolio render (weight DESC).

**Date-locked fixture caveat:** the overrides.jsonl dates are pinned to 2026-05-09's
7-day window. After approximately one week, all dates will fall outside the 7-day
window and the drift line will stop firing. Task 21/23 should consider fixed-clock
injection or relative-date templating to make these fixtures stable across calendar
dates.
