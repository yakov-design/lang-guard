# Lang-Guard

Catches the classic Hebrew/English mistake: you start typing before switching the keyboard
language and get gibberish (e.g. `akuo kfuko` instead of `שלום לכולם`).

## Install (any PC)
**[Download LangGuard.exe](https://github.com/yakov-design/lang-guard/raw/main/latest/LangGuard.exe)**, double-click it, answer **Yes** to install — it auto-starts with Windows and keeps itself updated from this repo. (If Windows SmartScreen warns, click "More info" → "Run anyway".)

## What it does
- Watches typing system-wide (AutoHotkey v2 keyboard hook — everything stays local, nothing leaves the PC).
- When a word looks like wrong-layout gibberish, a **gold bubble** appears next to the caret (with a sound):
  - **F10** or clicking the button → fixes **all the garbled words in the current burst**,
    retypes them in the intended language, **and switches the keyboard layout**.
  - **Esc**, clicking elsewhere, Dismiss → dismisses (a dismissed word won't nag again this session).
- **F10 also works any time** on what you just typed, even without a bubble (LangOver-style manual fix).
- **F10 straight after a fix takes it back** (text and keyboard language), and those words won't nag again this session.

## Multi-word fixing
It remembers the words typed in this window since your last click/arrow/Enter. Every word gets a
score: surely the wrong layout, maybe, no idea, or right as typed (it knows ~49k Hebrew and ~370k
English words). Enough evidence in a row brings the bubble; a fix converts the wrong words and
leaves the right ones before and after them alone. So "please send akuo kfuko" only converts the
last two words.

## Files
- `LangGuard.ahk` — bubble, keys, tray (AutoHotkey v2). `LangGuardCore.ahk` — the rules.
  **Reserved-name warning:** `edit`/`run` can't be variable names. **Never edit with PowerShell
  Set-Content** — it corrupts the Hebrew literals; use a proper editor.
- `common_english.txt` / `all_english.txt` / `common_hebrew.txt` — word lists, most frequent first.
  The Hebrew list is the OpenSubtitles 2018 word count from
  [hermitdave/FrequencyWords](https://github.com/hermitdave/FrequencyWords) (CC BY-SA 4.0), cut to
  Hebrew-letter words of 2+ letters.
- `tests\` — `selftest.ahk` (double-click: checks the rules, writes `selftest-result.txt`),
  `e2e.ahk` (starts Lang-Guard and types into a test box), and the Python copy of the rules.
- `Share\` — standalone package for other PCs: `LangGuard.exe` (word lists embedded),
  `Install Lang-Guard.bat` (installs + auto-start), `README.txt`. Zipped as `Lang-Guard-Share.zip`.

## Running it
- **As a script (Yakov's PC):** double-click `LangGuard.ahk` (needs AutoHotkey v2). It sets its own
  Startup shortcut. After a `git pull`: tray icon → Reload Script.
- **Other PCs:** the exe, see Install above. After editing, `Publish-Update.ps1` compiles and publishes.

## Control
- Tray icon → **Pause detection** / **Sound** on-off / Exit.

## Known limits
- Enter/Tab clears the tracked words (in chat apps the message may already be sent) — the space-triggered bubble usually catches it earlier.
- Rare false bubbles on words in neither word list; Dismiss (or F10 again after a fix) silences them for the session.
- Address bars and other auto-complete boxes add their own letters, so a fix can be one character off there.
- Simulated keystrokes won't work in elevated/admin windows.

## Tuning
Top of `LangGuardCore.ahk`: the rank settings and `THRESHOLD` (how much evidence brings a bubble),
`MAX_RUN` (words remembered). Top of `LangGuard.ahk`: `BUBBLE_MS` (bubble time). Change a rule in
`tests/detection_model.py` too, then `python tests/make_cases.py`.
