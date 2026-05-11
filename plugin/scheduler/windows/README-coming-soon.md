# Windows scheduler — v2 placeholder

`move-the-needle` v1 supports macOS only. Windows support (Task Scheduler-based) is scheduled for v2.

See `docs/superpowers/specs/2026-05-07-move-the-needle-design.md` § 12 (Future work) for v2 plans.

For now, on WSL or Git Bash, you can run `refresh.sh` manually:

```bash
bash ~/.claude/plugins/move-the-needle/scheduler/macos/refresh.sh
```

(Native Windows shell support and Task Scheduler integration are v2 deliverables.)
