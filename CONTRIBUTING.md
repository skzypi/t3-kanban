# Contributing

## Setup

- macOS 14+, Node.js 22.13+ (built-in `node:sqlite`). No `npm install`: there are no dependencies.
- For the menu bar app: Swift 6 toolchain (swift-tools-version 6.0). `swift build` works with the Command Line Tools; `swift test` needs full Xcode (XCTest).

## Run

```sh
npm start                                   # board server on http://localhost:3780
T3_USERDATA=<dir> npm start                 # read another T3 userdata folder
T3K_DATA_DIR=<dir> npm start                # keep manual card moves somewhere else
cd menubar && T3K_CONFIG=<config.json> T3K_DEBUG_WINDOW=1 swift run   # popover content in a normal window (=board: full board window)
cd menubar && ./install.sh                  # build and install the app from this checkout
```

## Test

```sh
npm test                    # Node: columns, overrides, guard, compact view, t3data on a fixture database
cd menubar && swift test    # Swift: KanbanCore (T3 database, column rules, counts, config, icon state, links, server plan, T3 launch)
```

Both suites must pass before a change is merged. UI changes: also check the board in a browser and the popover (`T3K_DEBUG_WINDOW=1`).

## Where to change what

| Change | File |
|---|---|
| T3 updated and the board broke | `src/threads.sql` (+ `test/fixtures/t3-fixture.sql` and `.expected.json`; both test suites run them) |
| Which column a session goes to | `src/column-rules.json` / `src/columns.js` and its Swift port `menubar/Sources/KanbanCore/ColumnRules.swift` (+ `test/fixtures/columns-cases.json`, run by both test suites) |
| Board look | `public/style.css`, `public/app.js` |
| Popover layout | `public/compact-model.js`, `menubar/Sources/T3KanbanApp/PopoverController.swift` |
| When the server starts/stops | `menubar/Sources/KanbanCore/ServerPlan.swift` (+ tests) |
| Installer / updater | `install.sh`, `uninstall.sh`, `menubar/install.sh` |
| App icon (Dock, Finder) | `menubar/scripts/make-icon.py` writes `menubar/Resources/AppIcon.icns` (needs Pillow; commit the `.icns`) |

## Rules

- Keep logic in pure, tested functions (`src/*.js`, `KanbanCore`); UI code only displays.
- T3's database stays read only. Only `src/t3data.js` may know its tables.
- No new dependencies without a strong reason.
- Nothing personal in the repo: no real paths, names, e-mails or data files. User data lives in `~/Library/Application Support/T3 Kanban/data`.
- Small commits with clear messages.
