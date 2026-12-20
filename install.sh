#!/bin/zsh
# T3 Kanban installer / updater.
#   curl -fsSL https://raw.githubusercontent.com/skzypi/t3-kanban/main/install.sh | zsh
# Downloads the code to ~/Library/Application Support/T3 Kanban/app, builds the menu bar
# app on this Mac and starts it. Run it again to update. Your data stays in
# ~/Library/Application Support/T3 Kanban/data.
set -euo pipefail

REPO_URL="${T3K_REPO:-https://github.com/skzypi/t3-kanban.git}"
BRANCH="${T3K_BRANCH:-main}"
BASE="$HOME/Library/Application Support/T3 Kanban"
SRC="$BASE/app"

say()  { print -P "%F{red}▍%f $1"; }
fail() { print -P "%F{red}✗%f $1" >&2; exit 1; }

say "T3 Kanban — installer"

# macOS 14+
major="$(sw_vers -productVersion | cut -d. -f1)"
(( major >= 14 )) || fail "Needs macOS 14 or newer (you have $(sw_vers -productVersion))."

# Xcode Command Line Tools (git + swift)
if ! xcode-select -p >/dev/null 2>&1 || ! command -v swift >/dev/null 2>&1; then
  xcode-select --install 2>/dev/null || true
  fail "Install the Xcode Command Line Tools (a macOS window just opened), then run this command again."
fi

# Node 22.13+ (built-in node:sqlite)
NODE="$(command -v node || true)"
[[ -n "$NODE" ]] || fail "Node.js 22 or newer is required: https://nodejs.org (LTS) or 'brew install node', then run this command again."
node_ok="$("$NODE" -e 'const [a,b]=process.versions.node.split(".").map(Number);console.log(a>22||(a===22&&b>=13)?1:0)')"
[[ "$node_ok" == 1 ]] || fail "Node.js $("$NODE" -v) is too old; install 22 LTS or newer: https://nodejs.org"

[[ -d "$HOME/.t3/userdata" ]] || say "Note: T3 Code data not found yet (~/.t3/userdata). Open T3 Code once; the board fills in by itself."

# Download or update the code
mkdir -p "$BASE"
if [[ -d "$SRC/.git" ]]; then
  say "Updating…"
  git -C "$SRC" fetch --depth 1 origin "$BRANCH"
  # The update replaces the code. Your own edits to it (e.g. a fix in src/t3data.js)
  # are saved first as a patch next to your data, so nothing disappears silently.
  if ! git -C "$SRC" diff --quiet HEAD; then
    mkdir -p "$BASE/data"
    patch_file="$BASE/data/local-changes-$(date +%Y%m%d-%H%M%S).patch"
    git -C "$SRC" diff --binary HEAD > "$patch_file"
    say "Your local code changes were saved to: $patch_file"
    say "Re-apply after the update (if still needed): git -C \"$SRC\" apply \"$patch_file\""
  fi
  git -C "$SRC" reset --hard FETCH_HEAD
else
  say "Downloading…"
  rm -rf "$SRC"
  git clone --depth 1 --branch "$BRANCH" "$REPO_URL" "$SRC"
fi

say "Building the menu bar app (about a minute the first time)…"
zsh "$SRC/menubar/install.sh"
say "Done. Look for the T3 Kanban icon in the menu bar."
say "If a menu bar manager (Bartender, Ice…) hides new icons, drag it into view."
