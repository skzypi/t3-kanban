#!/bin/zsh
# Removes T3 Kanban. Keeps your data unless you pass --all.
#   zsh ~/Library/Application\ Support/T3\ Kanban/app/uninstall.sh [--all]
set -euo pipefail
BASE="$HOME/Library/Application Support/T3 Kanban"

osascript -e 'quit app id "local.t3kanban.menubar"' 2>/dev/null || true
sleep 1
rm -rf "$HOME/Applications/T3 Kanban.app" "$HOME/Library/Logs/T3 Kanban" "$BASE/app" "$BASE/config.json"
if [[ "${1:-}" == "--all" ]]; then
  rm -rf "$BASE"
  echo "T3 Kanban removed, including data."
else
  echo "T3 Kanban removed. Your data is kept in: $BASE/data (use --all to delete it)."
fi
echo "If it still shows in System Settings → General → Login Items, remove it there."
