#!/bin/zsh
# Double-click to start T3 Kanban and open it in the browser.
cd "$(dirname "$0")"
export T3K_DATA_DIR="$HOME/Library/Application Support/T3 Kanban/data"
mkdir -p "$T3K_DATA_DIR"
if ! curl -s -o /dev/null http://localhost:3780/api/board; then
  nohup node --no-warnings server.js > /tmp/t3-kanban.log 2>&1 &
  sleep 1
fi
open http://localhost:3780
