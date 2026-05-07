#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_SRC="$REPO_ROOT/plugin"
PLUGIN_DEST="$HOME/.claude/plugins/move-the-needle"

if [ -e "$PLUGIN_DEST" ] && [ ! -L "$PLUGIN_DEST" ]; then
  echo "Refusing to overwrite non-symlink at $PLUGIN_DEST" >&2
  exit 1
fi

mkdir -p "$HOME/.claude/plugins"
ln -sfn "$PLUGIN_SRC" "$PLUGIN_DEST"
echo "Symlink: $PLUGIN_DEST -> $PLUGIN_SRC"
