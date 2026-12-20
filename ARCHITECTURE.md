# Architecture

T3 Kanban has two parts that run on the user's Mac and talk only to each other over `127.0.0.1`.

```
 T3 Code (read only)                     Node server (server.js, port 3780)            Clients
 ~/.t3/userdata/                         ┌──────────────────────────────────┐
   statev2.sqlite  ── src/t3data.js ───▶ │ readThreads → autoColumn         │ ─ GET /api/board ─▶ browser board (public/)
   server-runtime.json                   │   → applyOverride (src/columns)  │ ─ GET /api/board ─▶ menu bar app (icon counts)
   environment-id                        │ overrides store (src/overrides)  │ ◀ POST /api/override ─ drag & drop
                                         └──────────────────────────────────┘
 ~/Library/Application Support/T3 Kanban/data/overrides.json   ◀── manual card moves
```

## Parts

| Part | Files | Job |
|---|---|---|
| Data layer | `src/t3data.js` | The only code that knows T3's schema. Opens `statev2.sqlite` read only (`node:sqlite`, busy timeout 2 s) and returns plain thread objects. Also reads T3's origin and environment id to build card links. |
| Column logic | `src/columns.js` | Pure functions: `autoColumn` (where a thread belongs) and `applyOverride` (manual moves, see below). |
| Overrides | `src/overrides.js` | Manual moves in a JSON file in the data folder. |
| Request guard | `src/guard.js` | Accepts only `localhost`/`127.0.0.1` Host headers and same-origin JSON POSTs (blocks DNS rebinding and cross-site requests). |
| Server | `server.js` | No dependencies. `GET /api/board`, `POST /api/override`, static files from `public/`. Listens on `127.0.0.1` only. |
| Board UI | `public/` | Plain HTML/CSS/JS. Polls `/api/board` every 5 s while visible. `?view=compact` is the popover layout (`compact-model.js`). |
| Menu bar app | `menubar/` | Swift package. `KanbanCore` = logic without UI, fully unit tested. `T3KanbanApp` = AppKit shell. |

### Menu bar app

| Type | Job |
|---|---|
| `ServerManager` | Starts `node server.js` if nothing answers on port 3780. Stops it on quit only if it started it itself (a server started by hand is left alone). |
| `BoardPoller` | Reads `/api/board` every 5 s → `IconState` (red = to answer, yellow = to react, `!` = server down). At most one automatic start attempt per 30 s. |
| `PopoverController` | 420×640 popover: compact board in a `WKWebView`, native footer, offline panel. The page is unloaded when the popover closes, so it does not poll in the background. |
| `T3LaunchWatcher` | When T3 Code (Beta or Nightly) launches: make sure the server runs, then open the board in the browser (`openBoardOnT3Launch`). |
| `KanbanCore/*` | `AppConfig` (config.json), `BoardCounts`, `IconState`, `LinkPolicy` (which links open in the browser), `ServerHealth`, `ServerPlan` (start/stop decisions), `T3Launch`. |

## Columns

`autoColumn` in `src/columns.js`, first match wins:

1. Closed in T3 (`settledOverride` 1, or `settledAt` set and no `settledOverride` 0) → **Done** (only the last 7 days are shown).
2. An open T3 request (approval, question; any status other than `resolved`) → **To answer**.
3. Last run is active (`queued`, `preparing`, `starting`, `running`, `waiting`) → **In progress** (`W toku`).
4. Last run finished (`completed`, `failed`, `interrupted`, `cancelled`, `rolled_back`): if the last assistant message asks for a reply (ends with `?`, or a call to answer in its last 400 characters, English and Polish) → **To answer**, otherwise → **To react**.
5. Anything else (never run) → **To do**.

A manual move (drag) is stored with the automatic column at that moment; it applies only while the automatic column stays the same, so a new T3 state wins.

Subagent threads, archived and deleted threads are hidden. Snoozed threads are hidden unless "show snoozed" is on.

## Files on disk

| What | Where |
|---|---|
| Code (installed) | `~/Library/Application Support/T3 Kanban/app` (a shallow git clone of `main`) |
| User data | `~/Library/Application Support/T3 Kanban/data` (`overrides.json`, saved `.patch` files) |
| App config | `~/Library/Application Support/T3 Kanban/config.json` (`repoPath`, `nodePath`, `openBoardOnT3Launch`) |
| App | `~/Applications/T3 Kanban.app` (ad-hoc signed, login item) |
| Server log | `~/Library/Logs/T3 Kanban/server.log` |

## Decisions

- **Read only, local only.** T3's database is never written. The server binds to `127.0.0.1`; nothing leaves the Mac.
- **No dependencies.** Node 22.13+ ships `node:sqlite`, so there is no `npm install` and nothing to audit.
- **One file knows T3.** T3's database is internal and changes between versions; keeping all of it in `src/t3data.js` makes a breaking T3 update a one-file fix.
- **Web board reused in the popover.** The popover shows the same page in compact mode instead of a second native UI.
- **Logic separate from UI.** Column rules, counts and server decisions are pure and tested; AppKit and DOM code only display them.
- **Heuristic "To answer".** Detecting a question in text gives some false positives; a drag fixes a card, and the fix holds until T3's state changes.

Known limitations are listed in the [README](README.md#known-limitations).
