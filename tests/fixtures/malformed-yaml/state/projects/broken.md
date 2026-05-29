---
name: Broken
slug: broken
root: null
type: non-code
status: active
weight: 2
north_star: "This value has an unbalanced quote that will fail YAML parsing
created: 2026-04-01
last_check_in: 2026-04-01
---

## Current outcomes

- [ ] **An outcome that should never be reached** (in-progress)
  - [ ] If you see this rendered as today's pick, the parser is broken

## Notes

malformed-yaml fixture, broken sibling. The frontmatter contains an unbalanced double quote
on the `north_star` line — the value opens with `"` and never closes before the line ends.
Any conformant YAML 1.1/1.2 parser will reject this with an error like "found unexpected
end of stream" or "mapping values are not allowed here".

Per SKILL.md `## Parse the registry` step 3: this file should be skipped, with an error
accumulated keyed by the file's basename (`broken`). The valid.md sibling should still
parse cleanly and be picked as today's outcome. The brief's errors line should show
`[!] errors: 1 — see /needle-status`.
