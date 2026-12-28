# Lang-Guard — HE/EN Wrong-Layout Typing Detector — PROJECT WIREFRAME

> **Single source of truth.** Read this at the start of every session. Update it at the end of every slice.
> Last updated: 2026-12-28 (Slice 4). Slice numbers are PERMANENT (done slices keep theirs).

## Overview
Catches typing in the wrong keyboard language (`akuo kfuko` instead of `שלום לכולם`). A gold bubble
pops near the cursor; **F10** (or click) fixes ALL the garbled words just typed AND switches the
keyboard language. F10 also works any time without a bubble, and F10 straight after a fix takes it
back. Esc/clicking dismisses.

## Tech + how it runs
- **AutoHotkey v2**. On Yakov's PC it runs as **AutoHotkey64 + `LangGuard.ahk`** (the compiled exe is
  blocked there); it puts its own Startup shortcut in place the first time it runs.
- `LangGuard.ahk` = bubble, keys, tray. `LangGuardCore.ahk` = the rules (is this word the wrong
  layout, when to bubble, what a fix types). Word lists beside them: `common_english.txt`,
  `all_english.txt`, `common_hebrew.txt`.
- Other PCs: the compiled `LangGuard.exe` (word lists embedded), installed at `%LOCALAPPDATA%\Lang-Guard`,
  self-updating from the public repo (30s after start + every 6h). **Published exe is still v1.3.1.**
- Logs next to the script: `lang-guard.log` (starts, restarts), `error.log` (problems).

## Tests
- `python run_tests.py` (GitHub, Linux): structure of the scripts, and the Python copy of the rules
  (`tests/detection_model.py`) against `tests/cases.tsv`.
- **GitHub, Windows, every PR** (`.github/workflows/ahk-tests.yml`): the script loads in real AutoHotkey;
  `tests/selftest.ahk` makes the real rules answer all of `cases.tsv`; `tests/e2e.ahk` starts Lang-Guard
  and types into a test box with real key presses.
- Changing a rule: change it in `LangGuardCore.ahk` AND `tests/detection_model.py`, then
  `python tests/make_cases.py`. `python tests/measure_detection.py` scores the rules on real word counts.

## Shipping a tweak
1. Edit the `.ahk` files (NEVER with PowerShell Set-Content, it corrupts the Hebrew; use a real editor/Claude's Edit tool).
2. Bump `VERSION := "x.y.z"` at the top of `LangGuard.ahk`.
3. This PC: `git pull`, then tray icon > Reload Script.
4. Other PCs: run `Publish-Update.ps1` on the PC: compiles, pushes to GitHub; they follow within ~6h.
- Gotchas: `edit`/`run` are reserved AHK names; GitHub's raw CDN caches ~5 min (don't test an update immediately).

## Done (highlights)
### Slice 4 — Lang-Guard catches more, nags less, and a fix can be taken back (v1.5.0, script only, not published) ✅ 2026-12-28
- **What it fixes:** it missed most wrong-layout Hebrew (any word with ת, ף or ץ in it, every word under 4 letters, anything ending in ? or !) and it bubbled on correct Hebrew words whose keys spell English ones (בוא, תמיד, קשר, יקר). Measured on real word counts: bubble on the first wrong Hebrew word 39% → 74%, by the second word 62% → 96%; false bubbles per 1000 correct words: Hebrew 6.4 → 0.1, English 1.2 → 0.1. Also fixed: with no Startup shortcut yet, v1.4.0 stopped while starting.
- **What's new:** a Hebrew word list (49k words) beside the English ones; evidence adds up over words, so two short words (`tk nv`) are enough. F10 straight after a fix takes it back, and those words don't nag again. F10 with nothing typed goes to the program. Words typed in another window are forgotten. Dismiss covers every wrong word, not only the last. Numbers stay inside a fix (`nv vagv 5 cgrc`). A capital typed on the Hebrew layout is fixed too (`Hקךךם` → `Hello`). The keyboard switch uses the layout the PC has. A problem shows as a tray note.
- **How to use:** on the PC `git pull`, then tray icon > Reload Script. Nothing new to learn except: F10 again = undo.
- **Tested:** for the first time in real AutoHotkey, on Windows at GitHub, on every PR: 4,700 rule cases plus real typing into a test box (bubble, fix, undo, Backspace, 1,200 characters, Hebrew and English both ways, two windows). Not tested there: Chrome, Word, WhatsApp and the like, and the Startup shortcut on this PC.

### Slice 1 — Day-one plumbing: tests run on every PR, and open PRs keep themselves up to date ✅ 2026-10-19
- **What it fixes:** there was no shared way to run checks, and an open PR went stale whenever another one merged.
- **What's new:** `run_tests.py` finds every `test_*.py` by itself; GitHub runs it on every PR. After each merge, every open PR gets the default branch merged in (a real conflict gets a comment instead). The notes files (this wireframe, HANDOFF.md, DEPLOY-LEDGER.md) keep both sides on a merge. `CLAUDE.md` holds these mechanics.
- **How to use:** `python run_tests.py` locally; nothing else changes on the PC.
- **Tested:** `python run_tests.py` passes (the PR updater's own check runs on a throwaway repo).

### Slice 3 — Lang-Guard keeps working and starts with Windows (v1.4.0, script only, not published) ✅ 2026-12-25
- **What it fixes:** it went quiet after a while: its typing watch ended by itself after 1023 typed characters (an AutoHotkey default). And it didn't start at login: the Startup shortcut pointed at the exe, which is blocked on this PC.
- **What's new:** no length limit; if the typing watch ever ends it restarts within 10 s; after sleep or unlocking the PC the keyboard hook is put back fresh. Run as a script, it points the Startup shortcut at AutoHotkey + `LangGuard.ahk`. Starts and restarts go in `lang-guard.log` next to the script.
- **How to use:** on the PC pull, then start `LangGuard.ahk` once (tray > Reload Script if it is running). From then on it starts by itself at login.
- **Tested:** `python run_tests.py` (new `test_langguard_keeps_running.py`). AutoHotkey can't run in the sandbox: try it on the PC.

### Slice 2 — A fix never deletes correct text (v1.3.3, script only, not published) ✅ 2026-12-25
- **What it fixes:** after you used Backspace across a space, or pressed F10 / the bubble button while still typing the next word, the fix deleted the wrong number of characters and ate correct text. Now it removes exactly the garbled words.
- **Also:** Ctrl+Backspace, paste, cut, undo, redo and select-all make it forget the words typed so far (it can't follow those), and Esc on a bubble counts as Dismiss, as the bubble says (that word won't nag again this session).
- **How to use:** nothing new. On this PC: pull, then tray icon > Reload Script. Other PCs keep v1.3.1 until `Publish-Update.ps1` is run (not run here).
- **Tested:** new `test_langguard_script.py` checks the script's structure (brackets, Hebrew letters, version). **Not run:** AutoHotkey needs Windows, so the typing itself is tested on the PC.

- **v1.0–1.2 (2026-07-14)** — detection both directions (dictionary-based), bubble + F10 fix, multi-word
  burst fixing, layout switch, typo filters (impossible-Hebrew shapes, 1-letter-off English words),
  crash fix (removed MSAA caret lookup), bubble clamped to screen + flips above bottom-of-screen fields.
- **v1.3.x (2026-07-15)** — one-link install: exe self-installs + auto-starts on first run;
  re-running when installed says "already installed" (no zombie). Self-update verified end-to-end.

## Next slices
Order = priority. Numbers are taken only when a slice's PR opens.
- **next → Publish the fixed version to the other PCs.** Their exe is v1.3.1: it goes quiet after 1023 typed
  characters and has none of Slices 2-4. Needs Yakov's yes, then `Publish-Update.ps1` on the PC.
- **⏸ PARKED: SmartScreen blocks the download/first run on new PCs** ("Windows protected your PC": the exe is
  unsigned). Workaround: "More info → Run anyway" once per PC. Options: (1) Lang-Guard unblocks its own
  downloaded updates (needs Yakov's explicit OK); (2) submit the exe to Microsoft as a false positive (free,
  days); (3) code-signing certificate (~$100–400/yr), the proper fix. After each published update PCs may
  show the prompt again.
- **Caps Lock mistakes.** Hebrew layout + Caps Lock types English capitals (`AKUO`); offer the same fix and
  turn Caps Lock off.
- **A word sent with Enter before any space** is never checked (the text is gone by then). Idea: check on
  Enter and offer to retype it.
- **"Never for this word" list kept between restarts** (today a dismissed word is remembered until restart).
- **Known limit: browser address bars and other auto-complete boxes.** The box adds its own letters, so the
  Backspace count can be one off there.

## Session log
- **2026-07-14** — built v1 → v1.2.1: detection, bubble, multi-word F10 fix, auto-start (Yakov approved), typo filters. Tested end-to-end via injected-keystroke harness.
- **2026-07-15** — GitHub repo + self-update pipeline + one-link self-install (v1.3.0/1.3.1), both install paths tested.
- **2026-07-28** — Yakov reported Windows blocked the download on another PC (SmartScreen). Metadata prepared (v1.3.2, unpublished); mark-of-the-web auto-unblock blocked by classifier; decision parked to a later session.
- **2026-12-25** — Slices 2 and 3: exact Backspace counting; no 1023-character limit, restart, refresh after sleep, Startup shortcut as a script.
- **2026-12-28** — Slice 4: full review. Rules moved to `LangGuardCore.ahk`, Hebrew word list, undo, Windows tests at GitHub (the first real run found the startup bug in v1.4.0).
