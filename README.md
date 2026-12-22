# T3 Kanban

A kanban board for your [T3 Code](https://t3.codes) sessions, with a macOS menu bar app.
**[Polski niżej ↓](#polski)**

- Menu bar icon: **red** number = sessions waiting for your answer, **yellow** = finished and waiting for your reaction, **!** = T3's data cannot be read (details in the popover).
- Click the icon: compact board with a project picker. Click a card to open the session in your browser.
- **Pełna tablica** (full board) opens in an app window, or in your browser if you prefer; it is also at <http://localhost:3780>. Drag cards between columns (or Shift + ← → on a focused card) to fix the automatic sorting; "cofnij" on the card undoes it. Search with `/`.
- The full board opens by itself every time T3 Code starts (you can turn this off in the settings).
- **⚙** in the popover footer: settings (see [Settings](#settings-and-files)).
- Read-only: T3's database is never modified. Everything stays on your Mac, except one anonymous update check (below).

## Install

Requirements: macOS 14+, [Node.js 22 LTS or newer](https://nodejs.org), Xcode Command Line Tools (the installer offers them), T3 Code.

```sh
curl -fsSL https://raw.githubusercontent.com/skzypi/t3-kanban/main/install.sh | zsh
```

**Updates.** Once a day the app asks GitHub for its version file (`menubar/Resources/Info.plist` on `main`); nothing about you is sent, and you can turn it off in ⚙ (**Sprawdzaj aktualizacje**). When a newer version exists, the popover footer shows **NOWA WERSJA** and you get one notification; **Aktualizuj** in ⚙ updates in the background (log: `~/Library/Logs/T3 Kanban/update.log`). Your data and settings stay; your own code edits are saved as a `.patch` file. A checkout you built yourself only gets a reminder to rebuild.

You can also run the same command again to update. Updating replaces the downloaded code; if you edited it, your edits are first saved as a `.patch` file in the data folder (the installer prints where). The app starts at login (turn it off in ⚙ or in System Settings → General → Login Items).

If you use a menu bar manager (Bartender, Ice, Icey…), it may hide the new icon: drag it into the visible area.

## Known limitations

- **T3 Code updates can break the board.** It reads T3's internal database, which is not a public API. If the counts or cards look wrong after a T3 update, the fix belongs in `src/threads.sql` (the only query against T3's tables, used by the board and the menu bar app).
- **Node runs only while a board is open** (unless phone access is on in ⚙). The menu bar icon reads T3's database itself. The board server (`server.js`) starts when you open the popover or the full board and stops after 10 minutes without requests (5 / 10 / 30 in ⚙); the first open after that takes about a second. A board left in the background longer shows "Tablica śpi" until you click the menu bar icon or the board window.

## On the phone

Turn on **Tablica z telefonu (przez T3)** in ⚙. The board server then never goes to sleep (about 55 MB of memory) and the app restarts it if it stops. On the phone: T3 Code iPhone app → a thread → browser panel → `localhost:3780`, through T3's tunnel.

## Columns

| Column | When |
|---|---|
| **Do odpowiedzi** (to answer) | T3 waits for your approval/answer, or the agent's last message asks you something ("?", "let me know", "choose", "confirm"… and Polish equivalents) |
| **W toku** (in progress) | the agent is working |
| **Do reakcji** (to react) | the agent finished, nothing asked; a failed or interrupted run has a tag on its card ("błąd", "przerwana") |
| **Do zrobienia** (to do) | sessions never run, or moved there by hand |
| **Gotowe** (done) | sessions closed in T3 (last 7 days) |

Dragging a card fixes one round: when the agent starts working again, the session goes back to automatic sorting. Moving a card to **Gotowe** does not close the session in T3.

## Settings and files

| What | Where |
|---|---|
| Settings | ⚙ in the popover footer: start at login, open the board when T3 Code starts, full board in an app window or the browser, what the icon shows (both counters / only "to answer" / a dot), server sleep after 5 / 10 / 30 min, board from the phone (server never sleeps), updates (check daily, check now, update), restart server, show log, quit. Stored in `~/Library/Application Support/T3 Kanban/config.json` (`openBoardOnT3Launch`, `fullBoardIn`, `iconStyle`, `idleExitMinutes`, `phoneAccess`, `checkForUpdates`); updating keeps them. |
| Your data (manual card moves) | `~/Library/Application Support/T3 Kanban/data/` |
| Server log | `~/Library/Logs/T3 Kanban/server.log` |
| Update log | `~/Library/Logs/T3 Kanban/update.log` |

## Uninstall

```sh
zsh ~/Library/Application\ Support/T3\ Kanban/app/uninstall.sh        # keeps your data
zsh ~/Library/Application\ Support/T3\ Kanban/app/uninstall.sh --all  # removes everything
```

## Development

```sh
npm test                       # board logic (Node 22, no dependencies)
npm start                      # board server on http://localhost:3780
cd menubar && swift test       # menu bar app logic (needs full Xcode: XCTest is not in the Command Line Tools)
cd menubar && ./install.sh     # build and install the app from this checkout
T3K_CONFIG=<config.json> T3K_DEBUG_WINDOW=1 swift run   # popover content in a normal window (=board: the full board window)
```

T3 Code's database layout is read in `src/t3data.js`; if the board breaks after a T3 update, look there.

How it works inside: [ARCHITECTURE.md](ARCHITECTURE.md). How to change and test it: [CONTRIBUTING.md](CONTRIBUTING.md).

---

## Polski

Tablica kanban sesji [T3 Code](https://t3.codes) z aplikacją w pasku menu macOS.

- Ikona w pasku: **czerwona** liczba = sesje czekające na Twoją odpowiedź, **żółta** = skończone, czekają na reakcję, **!** = nie da się odczytać danych T3 (szczegóły w okienku).
- Klik w ikonę: kompaktowa tablica z wyborem projektu. Klik w kartę otwiera sesję w przeglądarce.
- **Pełna tablica** otwiera się w oknie aplikacji albo, jeśli wolisz, w przeglądarce; jest też pod <http://localhost:3780>. Przeciągaj karty, żeby poprawić automatyczne sortowanie.
- Pełna tablica otwiera się sama przy każdym starcie T3 Code (można wyłączyć w ustawieniach).
- **⚙** w stopce okienka: ustawienia (start przy logowaniu, gdzie otwierać tablicę, co pokazuje ikona, po ilu minutach usypiać serwer, tablica z telefonu (serwer nie zasypia), aktualizacje, restart serwera, log, zakończenie).
- Tylko odczyt: baza T3 nie jest zmieniana. Wszystko zostaje na Twoim Macu, poza jednym anonimowym sprawdzeniem wersji (niżej).

### Na telefonie

1. W ⚙ włącz **Tablica z telefonu (przez T3)**. Serwer tablicy przestaje zasypiać (ok. 55 MB pamięci), a aplikacja sama go podnosi, gdyby padł.
2. Zainstaluj aplikację T3 Code na iPhonie i zaloguj się.
3. Otwórz wątek, panel przeglądarki i wpisz `localhost:3780`. Połączenie idzie przez tunel T3.

### Instalacja

Wymagania: macOS 14+, [Node.js 22 LTS lub nowszy](https://nodejs.org), narzędzia Xcode Command Line Tools (instalator je zaproponuje), T3 Code.

```sh
curl -fsSL https://raw.githubusercontent.com/skzypi/t3-kanban/main/install.sh | zsh
```

**Aktualizacje.** Raz dziennie aplikacja pyta GitHuba o plik wersji (`menubar/Resources/Info.plist` z `main`); nic o Tobie nie jest wysyłane, a w ⚙ możesz to wyłączyć (**Sprawdzaj aktualizacje**). Gdy jest nowsza wersja, w stopce okienka pojawia się **NOWA WERSJA** i dostajesz jedno powiadomienie; **Aktualizuj** w ⚙ aktualizuje w tle (log: `~/Library/Logs/T3 Kanban/update.log`). Twoje dane i ustawienia zostają; własne zmiany w kodzie zapiszą się jako plik `.patch`. Wersja zbudowana samodzielnie z repo dostaje tylko przypomnienie, żeby ją przebudować.

Ta sama komenda też aktualizuje aplikację. Aktualizacja podmienia pobrany kod; jeśli coś w nim zmieniłeś, Twoje zmiany zostaną najpierw zapisane jako plik `.patch` w folderze danych (instalator wypisze gdzie). Aplikacja startuje przy logowaniu (wyłączysz w ⚙ albo w Ustawieniach systemowych → Ogólne → Elementy logowania). Jeśli menedżer paska menu (Bartender, Ice, Icey…) schowa ikonę, przeciągnij ją do widocznej części.

### Znane ograniczenia

- **Aktualizacja T3 Code może zepsuć tablicę.** Tablica czyta wewnętrzną bazę T3, która nie jest publicznym API. Jeśli po aktualizacji T3 liczby lub karty się nie zgadzają, poprawka należy do `src/threads.sql`.
- **Testy aplikacji (`swift test`) wymagają pełnego Xcode**; same Command Line Tools nie mają XCTest.

Ustawienia, dane i log: patrz tabela „Settings and files” wyżej. Odinstalowanie: `zsh ~/Library/Application\ Support/T3\ Kanban/app/uninstall.sh` (dodaj `--all`, żeby usunąć też dane).

## License

MIT — see [LICENSE](LICENSE). Jost font: SIL Open Font License (`menubar/Resources/Jost-OFL.txt`).
