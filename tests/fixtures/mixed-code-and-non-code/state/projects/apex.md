---
name: APEX
slug: apex
# NOTE: developer-machine-only path; v1 limitation. Substitute manually if running on another machine.
# Mirrors the single-clear-winner fixture: apex points at the worktree itself (a real git repo
# with recent commits) so the code-path branch of `## Live signals (momentum)` is exercised.
root: /Users/merryldmello/Desktop/Projects/OneThingThatMovesTheNeedle/.worktrees/move-the-needle-impl
type: code
status: active
weight: 3
north_star: "Ship B2B beta to first 10 customers by 2026-08-31"
created: 2026-05-07
last_check_in: 2026-05-07
---

## Current outcomes

- [ ] **OAuth flow live in production** (in-progress)
  - [x] Provider integration scaffolded
  - [x] Token refresh logic
  - [x] Error states UI
  - [ ] E2E tests on staging
  - [ ] Promote to prod

- [ ] **Pricing page copy v1** (planned)
  - [ ] Draft three tiers
  - [ ] Sarah's feedback
  - [ ] Wire to Stripe checkout

## Notes

Mixed code + non-code fixture. APEX is the **code-path** project: `type: code`, `root` points
at the worktree (a real git repo with recent commits) so the `git -C <root> log --since=7.days`
branch of `## Live signals (momentum)` fires and sets `has_recent_activity = true`.

Score breakdown (today = 2026-05-29):
  shipping_proximity = 3/5 = 0.60
  weight_factor      = 3/3 = 1.0
  status_factor      = 1.0 (in-progress)
  base               = 0.60 × 1.0 × 1.0 = 0.60
  momentum_bonus     = 0.15 (worktree has commits within 7 days)
  deadline_bonus     = 0 (no due date)
  score              = 0.60 + 0.15 + 0 = 0.75

steps_remaining = 2.

**Date-locked fixture caveat:** scores computed for today = 2026-05-29. `recent_activity`
depends on the worktree continuing to have a commit within the last 7 days at run time;
also depends on `last_check_in` distance for non-code peers. Task 23 to address with
fixed-clock injection.
