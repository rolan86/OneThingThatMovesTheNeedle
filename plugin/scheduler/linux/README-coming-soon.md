# Linux scheduler — v2 placeholder

`move-the-needle` v1 supports macOS only. Linux support (systemd-timer-based) is scheduled for v2.

See `docs/superpowers/specs/2026-05-07-move-the-needle-design.md` § 12 (Future work) for v2 plans.

For now, you can run `refresh.sh` manually:

```bash
bash ~/.claude/plugins/move-the-needle/scheduler/macos/refresh.sh
```

(The script itself is platform-agnostic bash; the v2 work is the systemd-timer wrapper to invoke it on schedule.)
