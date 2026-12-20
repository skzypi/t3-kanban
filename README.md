# T3 Kanban

A kanban board for your [T3 Code](https://t3.codes) sessions, with a macOS menu bar app.
**[Polski niżej ↓](#polski)**

- Menu bar icon: **red** number = sessions waiting for your answer, **yellow** = finished and waiting for your reaction, **!** = T3's data cannot be read (details in the popover).
- Click the icon: compact board with a project picker. Click a card to open the session in your browser.
- Full board in the browser: <http://localhost:3780> (drag cards between columns to fix the automatic sorting).
- The board opens by itself in your browser every time T3 Code starts (you can turn this off, see [Settings](#settings-and-files)).
- Read-only: T3's database is never modified. Everything stays on your Mac.

## Install

Requirements: macOS 14+, [Node.js 22 LTS or newer](https://nodejs.org), Xcode Command Line Tools (the installer offers them), T3 Code.

```sh
curl -fsSL https://raw.githubusercontent.com/skzypi/t3-kanban/main/install.sh | zsh
```

Run the same command again to update. Updating replaces the downloaded code; if you edited it, your edits are first saved as a `.patch` file in the data folder (the installer prints where). The app starts at login (turn it off in System Settings → General → Login Items).

If you use a menu bar manager (Bartender, Ice, Icey…), it may hide the new icon: drag it into the visible area.

## Known limitations

- **T3 Code updates can break the board.** It reads T3's internal database, which is not a public API. If the counts or cards look wrong after a T3 update, the fix belongs in `src/threads.sql` (the only query against T3's tables, used by the board and the menu bar app).
- **The board opens on every T3 start.** Turn it off with `"openBoardOnT3Launch": false` in `config.json` (see below), then restart the app.
- **Node runs only while a board is open.** The menu bar icon reads T3's database itself. The board server (`server.js`) starts when you open the popover or the full board and stops after 10 minutes without requests; the first open after that takes about a second. A browser tab left in the background longer shows "Tablica śpi" until you click the menu bar icon.

## Columns

| Column | When |
|---|---|
| **To answer** | T3 waits for your approval/answer, or the agent's last message asks you something ("?", "let me know", "choose", "confirm"… and Polish equivalents) |
| **W toku** (in progress) | the agent is working |
| **To react** | the agent finished, nothing asked |
| **To do** | sessions never run, or moved there by hand |
| **Done** | sessions closed in T3 (last 7 days) |

## Settings and files

| What | Where |
|---|---|
| Settings | `~/Library/Application Support/T3 Kanban/config.json` — set `"openBoardOnT3Launch": false` to stop opening the board when T3 starts, then restart the app |
| Your data (manual card moves) | `~/Library/Application Support/T3 Kanban/data/` |
| Server log | `~/Library/Logs/T3 Kanban/server.log` |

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
T3K_CONFIG=<config.json> T3K_DEBUG_WINDOW=1 swift run   # popover content in a normal window
```

T3 Code's database layout is read in `src/t3data.js`; if the board breaks after a T3 update, look there.

How it works inside: [ARCHITECTURE.md](ARCHITECTURE.md). How to change and test it: [CONTRIBUTING.md](CONTRIBUTING.md).

---

## Polski

Tablica kanban sesji [T3 Code](https://t3.codes) z aplikacją w pasku menu macOS.

- Ikona w pasku: **czerwona** liczba = sesje czekające na Twoją odpowiedź, **żółta** = skończone, czekają na reakcję, **!** = nie da się odczytać danych T3 (szczegóły w okienku).
- Klik w ikonę: kompaktowa tablica z wyborem projektu. Klik w kartę otwiera sesję w przeglądarce.
- Pełna tablica: <http://localhost:3780> (przeciągaj karty, żeby poprawić automatyczne sortowanie).
- Tablica otwiera się sama w przeglądarce przy każdym starcie T3 Code (można wyłączyć, patrz niżej).
- Tylko odczyt: baza T3 nie jest zmieniana. Wszystko zostaje na Twoim Macu.

### Instalacja

Wymagania: macOS 14+, [Node.js 22 LTS lub nowszy](https://nodejs.org), narzędzia Xcode Command Line Tools (instalator je zaproponuje), T3 Code.

```sh
curl -fsSL https://raw.githubusercontent.com/skzypi/t3-kanban/main/install.sh | zsh
```

Ta sama komenda aktualizuje aplikację. Aktualizacja podmienia pobrany kod; jeśli coś w nim zmieniłeś, Twoje zmiany zostaną najpierw zapisane jako plik `.patch` w folderze danych (instalator wypisze gdzie). Aplikacja startuje przy logowaniu (wyłączysz w Ustawieniach systemowych → Ogólne → Elementy logowania). Jeśli menedżer paska menu (Bartender, Ice, Icey…) schowa ikonę, przeciągnij ją do widocznej części.

### Znane ograniczenia

- **Aktualizacja T3 Code może zepsuć tablicę.** Tablica czyta wewnętrzną bazę T3, która nie jest publicznym API. Jeśli po aktualizacji T3 liczby lub karty się nie zgadzają, poprawka należy do `src/threads.sql`.
- **Tablica otwiera się przy każdym starcie T3.** Wyłączysz to wpisem `"openBoardOnT3Launch": false` w `config.json`, potem uruchom aplikację ponownie.
- **Testy aplikacji (`swift test`) wymagają pełnego Xcode**; same Command Line Tools nie mają XCTest.

Ustawienia, dane i log: patrz tabela „Settings and files” wyżej. Odinstalowanie: `zsh ~/Library/Application\ Support/T3\ Kanban/app/uninstall.sh` (dodaj `--all`, żeby usunąć też dane).

## License

MIT — see [LICENSE](LICENSE). Jost font: SIL Open Font License (`menubar/Resources/Jost-OFL.txt`).
