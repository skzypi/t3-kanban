# Architecture

T3 Kanban has two parts that run on the user's Mac and talk only to each other over `127.0.0.1`.
Both read T3's database themselves, read only, with the same query and the same column rules.

```
 T3 Code (read only)                     Node server (server.js, port 3780)            Clients
 ~/.t3/userdata/                         ┌──────────────────────────────────┐
   statev2.sqlite  ── src/t3data.js ───▶ │ readThreads → autoColumn         │ ─ GET /api/board ─▶ browser board (public/)
   server-runtime.json                   │   → applyOverride (src/columns)  │ ─ GET /api/board ─▶ popover (compact board)
   environment-id                        │ overrides store (src/overrides)  │ ◀ POST /api/override ─ drag & drop
        │                                └──────────────────────────────────┘
        │        shared: src/threads.sql (the query), src/column-rules.json (statuses, reply phrases)
        │                                ┌──────────────────────────────────┐
        └──── KanbanCore.T3Database ───▶ │ menu bar app: LocalBoard → icon  │  (no server needed for the icon)
                                         └──────────────────────────────────┘
 ~/Library/Application Support/T3 Kanban/data/overrides.json   ◀── manual card moves (written by Node only)
```

The app starts the Node server only when a board is opened (popover, "Pełna tablica", T3 Code launch)
and passes `T3K_IDLE_EXIT_MS` (10 minutes by default, 5 / 10 / 30 in settings), so that server exits when
nobody uses it. A server
started with `npm start` / `start.command` never exits by itself. A browser tab left hidden longer than
that shows "Tablica śpi" and recovers by itself once the server runs again (click the menu bar icon; the
board window starts the server again when it becomes the key window).

## Parts

| Part | Files | Job |
|---|---|---|
| Query | `src/threads.sql` | The one SQL query against T3's schema, run by Node and by the app. |
| Data layer | `src/t3data.js` | Runs `threads.sql` on `statev2.sqlite` read only (`node:sqlite`, busy timeout 2 s) and returns plain thread objects. Also reads T3's origin and environment id to build card links. |
| Column logic | `src/columns.js`, `src/column-rules.json` | Pure functions: `autoColumn` (where a thread belongs) and `applyOverride` (manual moves, see below). Statuses and reply phrases are in the JSON file, shared with the app. |
| Idle exit | `src/idle.js` | Exits the server after `T3K_IDLE_EXIT_MS` without requests (only set by the app). |
| Overrides | `src/overrides.js` | Manual moves in a JSON file in the data folder. |
| Request guard | `src/guard.js` | Accepts only `localhost`/`127.0.0.1` Host headers and same-origin JSON POSTs (blocks DNS rebinding and cross-site requests). |
| Server | `server.js` | No dependencies. `GET /api/board`, `POST /api/override`, static files from `public/`, the Jost font from `menubar/Resources`. Listens on `127.0.0.1` only. |
| Board UI | `public/` | Plain HTML/CSS/JS. Polls `/api/board` every 5 s while visible. `?view=compact` is the popover layout. Pure logic (sections, project list, search) is in `compact-model.js`. A refresh updates existing card nodes instead of rebuilding the page, so focus and a half-finished click survive it. |
| Menu bar app | `menubar/` | Swift package. `KanbanCore` = logic without UI, fully unit tested. `T3KanbanApp` = AppKit shell. |

### Menu bar app

| Type | Job |
|---|---|
| `ServerManager` | With `phoneAccess` on (⚙, default off) the server runs with no idle exit and `keepAlive()` (at launch and on every 5 s poll tick) starts it when nothing answers (after 3 failed starts in a row, at most once a minute until a server stays up 30 s; the probe is a cheap `HEAD /`); switching it restarts only an app-owned server. Starts `node server.js` on demand if nothing answers on port 3780, with the idle exit set. Stops it on quit only if it started it itself (a server started by hand is left alone); adopts its own leftover server via `data/server.pid`. |
| `BoardPoller` | Every 5 s `LocalBoard.read` on T3's database (off the main thread) → `IconState` (red = to answer, yellow = to react, `!` = T3 data cannot be read). No server involved. |
| `PopoverController` | 420×640 popover: compact board in a `WKWebView`, native footer (`PEŁNA TABLICA · POWERED BY LORD · ⚙`; the centre becomes a red `NOWA WERSJA <short>` while an update is available, click → ⚙), offline panel. Opening it starts the server if needed; the page is unloaded when the popover closes, so it does not poll in the background. The gear swaps the board for `SettingsView`. |
| `SettingsView` | Native settings panel inside the popover (no WebKit), in a vertical scroll view so every row fits the 640 px popover; includes the "Aktualizacje" block (state line, "Aktualizuj", "Sprawdź teraz", update log). Shows `AppConfig` choices and reports changes; `AppDelegate` saves them (`AppConfig.save`) and applies them at once (icon style, board target, T3 launch; idle minutes from the next server start; the phone switch at once, restarting only the app's own server). Login item state is read from the system (`LoginItem`, `SMAppService`). |
| `BoardWindowController` | "Pełna tablica" in an `NSWindow` with a `WKWebView` (1200×800, frame autosaved as `T3KanbanBoard`). Created on open, released on close. Opening brings it to the front; while it is open the app has a Dock icon and a Cmd-Tab entry (activation policy `.regular`, back to `.accessory` on close); a Dock click shows it again. |
| `ExternalLinks` | Web view delegate shared by the popover and the board window: board URLs stay, the rest opens in the default browser (`LinkPolicy`). |
| `UpdateChecker` | 60 s after launch, then every 24 h (and on "Sprawdź teraz"): one `GET` of the version file (below) → `UpdateStatus`. Off when `checkForUpdates` is false (no requests, timer stopped). Nothing about timing is stored. |
| `UpdateNotifier` | One macOS notification per new build (`updateNotifiedBuild` in `UserDefaults`); none for a dev build (`swift run`) or outside an `.app`. A click opens the popover on ⚙. |
| `UpdateRunner` | "Aktualizuj" (standard install only): runs `install.sh` from `main` in the background (`UpdateCommand`), output appended to `~/Library/Logs/T3 Kanban/update.log`; stores the target build (`updateTargetBuild`) so the new app can tell success from failure at launch (`UpdatePolicy.launchVerdict`). Watchdogs: still alive 30 s after exit 0 → failed; no exit after 10 min → "trwa za długo". |
| `T3LaunchWatcher` | When T3 Code (Beta or Nightly) launches: make sure the server runs, then open the full board where the settings say (`openBoardOnT3Launch`, `fullBoardIn`). |
| `KanbanCore/*` | `T3Database` (read-only SQLite, `import SQLite3`), `ColumnRules` (Swift port of `columns.js`), `LocalBoard` (icon counts incl. manual moves), `AppConfig` (config.json and settings: defaults, old files, saving without losing unknown keys), `BoardCounts`, `IconState` + `IconBadge` (what the icon shows per `IconStyle`), `LinkPolicy` (which links open in the browser), `ServerHealth`, `ServerPlan` (start/stop decisions, idle exit), `T3Launch`, `UpdateCheck` (`UpdateRequest`, `ReleaseInfo`: the exact request and plist parsing), `UpdatePolicy` (update status, notify once per build, standard vs developer install, launch verdict, Polish texts), `UpdateCommand` (the update command and its environment). |

### One source of truth for Node and Swift

- The query is `src/threads.sql` and the rules are `src/column-rules.json`; the app reads both from `repoPath` on every poll.
- `test/fixtures/columns-cases.json` (incl. Polish words and the 400-character tail) and `test/fixtures/t3-fixture.sql` + `.expected.json` run in both `npm test` and `swift test`.
- Word boundaries are written as `(?<![\p{L}\p{N}_])` / `(?![\p{L}\p{N}_])` (JS `\b` does not know Polish letters); the tail is counted in UTF-16 units like `slice(-400)`.
- When T3 is closed its `-shm` file may be gone; Apple's SQLite then cannot open the WAL database read only, so the app reads it with `immutable=1` (Node's bundled SQLite creates the `-shm` file instead).

## Columns

`autoColumn` in `src/columns.js`, first match wins:

1. Closed in T3 (`settledOverride` 1, or `settledAt` set and no `settledOverride` 0) → **Gotowe** (done) (only the last 7 days are shown).
2. An open T3 request (approval, question; status `pending`) → **Do odpowiedzi** (answer).
3. Last run is active (`queued`, `preparing`, `starting`, `running`, `waiting`) → **In progress** (`W toku`).
4. Last run finished (`completed`, `failed`, `interrupted`, `cancelled`, `rolled_back`): if the end of the last assistant message asks for a reply (see below) → **Do odpowiedzi**, otherwise → **Do reakcji** (react).
5. Anything else (never run) → **Do zrobienia** (todo).

"Asks for a reply" looks at the last 400 characters, after removing links and code blocks. Everything is in `src/column-rules.json`: `askWords` count as whole words anywhere ("odpisz", "let me know"), `askClauseStart` only where an order can start ("Pick one", "please confirm", not "I can confirm"), `askPatterns` are regular expressions valid in both JS and ICU (a question ending its line, a question followed by at most two sentences, "czekam na Twoją…", "Odpowiedź: D1 A"). `replyPhrasesPl` / `replyPhrasesEn` are read only by apps up to 0.4.1, which decode the same file; do not remove them while such an app may read a newer checkout.

A manual move (drag) lasts for one round of the session. It is stored with the automatic column and the `round` from `threads.sql` (number of the last run + id of the open request); when either changes, the T3 state wins again. Moves saved by older versions have no round and follow the column only.

A session whose last run failed or was interrupted / cancelled gets a tag on its card ("błąd", "przerwana"); the column does not change.

Subagent threads, archived and deleted threads are hidden. Snoozed threads are hidden unless "show snoozed" is on.

## Files on disk

| What | Where |
|---|---|
| Code (installed) | `~/Library/Application Support/T3 Kanban/app` (a shallow git clone of `main`) |
| User data | `~/Library/Application Support/T3 Kanban/data` (`overrides.json`, saved `.patch` files) |
| App config | `~/Library/Application Support/T3 Kanban/config.json` (`repoPath`, `nodePath` from the installer; `openBoardOnT3Launch`, `fullBoardIn` `window`/`browser`, `iconStyle` `both`/`answerOnly`/`dot`, `idleExitMinutes` 5/10/30, `checkForUpdates` (default true) from the settings panel; all optional). `menubar/install.sh` only updates the paths and keeps the rest. |
| App | `~/Applications/T3 Kanban.app` (ad-hoc signed, login item) |
| Server log | `~/Library/Logs/T3 Kanban/server.log` |
| Update log | `~/Library/Logs/T3 Kanban/update.log` (appended, a header per run, emptied first above 1 MB) |

## Decisions

- **Read only, local only, except one anonymous check.** T3's database is never written. The server binds to `127.0.0.1`. The only outgoing request is the app's update check: `GET https://raw.githubusercontent.com/skzypi/t3-kanban/main/menubar/Resources/Info.plist` (ephemeral session, no cookies, no query string, the only header the app sets is `User-Agent: T3Kanban`), once a day and on "Sprawdź teraz", off with `checkForUpdates: false`. Nothing about the user or their sessions is sent. Updating itself downloads `install.sh` from the same place only when the user clicks "Aktualizuj".
- **No dependencies.** Node 22.13+ ships `node:sqlite`, so there is no `npm install` and nothing to audit.
- **One file knows T3.** T3's database is internal and changes between versions; keeping the query in `src/threads.sql` makes a breaking T3 update a one-file fix for both Node and the app.
- **Server on demand.** The icon reads SQLite directly; Node (~50 MB) runs only while a board is in use.
- **Web board reused in the popover.** The popover shows the same page in compact mode instead of a second native UI.
- **Logic separate from UI.** Column rules, counts and server decisions are pure and tested; AppKit and DOM code only display them.
- **Heuristic "To answer".** Detecting a question in text gives some false positives; a drag fixes a card, and the fix holds for the current round of the session.

Known limitations are listed in the [README](README.md#known-limitations).
