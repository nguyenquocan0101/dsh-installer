#!/usr/bin/env bash
# Starts DeepSeek Harness in your browser. Closing this window (or Ctrl+C) stops dsh.
DSH_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ ! -f "$DSH_DIR/repo/package.json" ]; then
  echo " dsh is not installed in $DSH_DIR/repo. Run install-dsh.sh first."
  read -r -p " Press Enter to close." _
  exit 1
fi
export PATH="$DSH_DIR/tools/node/bin:$PATH"
cd "$DSH_DIR/repo" || exit 1
exec pnpm -s dsh web "$@"
