#!/bin/zsh
# Builds "T3 Kanban.app", installs it to ~/Applications, writes its config and starts it.
# Safe to run again after changes (quits the running copy first).
set -euo pipefail

HERE="${0:A:h}"
REPO="${HERE:h}"
NODE="$(command -v node || true)"
if [[ -z "$NODE" ]]; then
  echo "Nie znaleziono node w PATH. Zainstaluj Node 22+ i uruchom ponownie." >&2
  exit 1
fi

# BEGIN write_config
# Writes config.json with JSON.stringify, so paths containing " or \ stay valid JSON.
# Values go in through the environment, never into the JS source.
# Args: file, repoPath, nodePath, openBoardOnT3Launch ("false" = off, anything else = on).
write_config() {
  local tmp="$1.tmp.$$"
  T3K_CFG_REPO="$2" T3K_CFG_NODE="$3" T3K_CFG_OPEN="$4" "$3" -e '
    const e = process.env;
    process.stdout.write(JSON.stringify({
      repoPath: e.T3K_CFG_REPO,
      nodePath: e.T3K_CFG_NODE,
      openBoardOnT3Launch: e.T3K_CFG_OPEN !== "false",
    }, null, 2) + "\n");
  ' > "$tmp" && mv "$tmp" "$1"
}
# END write_config

cd "$HERE"
swift build -c release
APP="$HERE/build/T3 Kanban.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/T3KanbanApp" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/Jost.ttf Resources/Jost-OFL.txt "$APP/Contents/Resources/"
codesign --force --sign - "$APP"

if [[ -z "${T3K_SKIP_OPEN:-}" ]]; then
  osascript -e 'quit app id "local.t3kanban.menubar"' 2>/dev/null || true
  sleep 1
fi

DEST="$HOME/Applications/T3 Kanban.app"
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$APP" "$DEST"

CFG_DIR="$HOME/Library/Application Support/T3 Kanban"
CFG="$CFG_DIR/config.json"
mkdir -p "$CFG_DIR/data"
# Older versions kept manual card moves inside the repo: move them once.
if [[ -f "$REPO/data/overrides.json" && ! -f "$CFG_DIR/data/overrides.json" ]]; then
  cp "$REPO/data/overrides.json" "$CFG_DIR/data/overrides.json"
fi
OPEN_BOARD=true
if [[ -f "$CFG" ]]; then
  OPEN_BOARD="$(plutil -extract openBoardOnT3Launch raw -o - "$CFG" 2>/dev/null || echo true)"
fi
write_config "$CFG" "$REPO" "$NODE" "$OPEN_BOARD"

[[ -z "${T3K_SKIP_OPEN:-}" ]] && open "$DEST"
echo "Installed: $DEST"
echo "Settings: $CFG"
