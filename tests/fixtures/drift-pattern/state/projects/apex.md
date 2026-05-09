---
name: APEX
slug: apex
root: null
type: non-code
status: active
weight: 4
north_star: "Ship B2B beta to first 10 customers by 2026-08-31"
created: 2026-04-15
last_check_in: 2026-05-08
---

## Current outcomes

- [ ] **OAuth flow live in production** (in-progress)
  - [x] Provider integration scaffolded
  - [x] Token refresh logic
  - [ ] Error states UI
  - [ ] E2E tests on staging
  - [ ] Promote to prod

- [ ] **Pricing page copy v1** (planned)
  - [ ] Draft three tiers
  - [ ] Sarah's feedback
  - [ ] Wire to Stripe checkout

## Notes

Drift-pattern fixture. APEX is set up as `type: non-code` (with `root: null`) so the
status view's staleness derivation does not need to invoke `git -C <root> log` — keeps
the fixture hermetic and avoids depending on a real repo path. APEX is the project the
user keeps overriding to (overrode_to in overrides.jsonl).

last_check_in = 2026-05-08 (1 day before today = 2026-05-09 → staleness_days = 1).
weight = 4 → sorts first in the portfolio render (weight DESC, then slug ASC).

**Date-locked fixture caveat:** the overrides.jsonl dates are pinned to 2026-05-09's
7-day window. After approximately one week, all dates will fall outside the 7-day
window and the drift line will stop firing. Task 21/23 should consider fixed-clock
injection or relative-date templating to make these fixtures stable across calendar
dates.
