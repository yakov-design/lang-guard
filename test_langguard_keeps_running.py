"""Lang-Guard must keep watching the keyboard (Dec 2026: it went quiet after a while of typing,
and did not start with Windows). AutoHotkey can't run here, so this checks the script's wiring."""
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "LangGuard.ahk"), encoding="utf-8").read()
fails = 0

def check(name, ok):
    global fails
    print(("  ok    " if ok else "  FAIL  ") + name)
    fails += 0 if ok else 1

m = re.search(r'^ih := InputHook\("([^"]*)"\)', src, re.M)
opts = m.group(1).split() if m else []
check("the typing hook has no 1023-character limit (L0)", "L0" in opts)
check("the typing hook ignores Lang-Guard's own retyping (I1)", "I1" in opts)
check("the typing hook is restarted when it ends", re.search(r"^ih\.OnEnd := HookEnded", src, re.M) is not None)
check("a timer re-checks the typing hook", "SetTimer(RestartHook, 10000)" in src and "!ih.InProgress" in src)
check("hooks are refreshed after sleep (WM_POWERBROADCAST)", "OnMessage(0x218, PowerChanged)" in src)
check("hooks are refreshed after unlock (WM_WTSSESSION_CHANGE)", "OnMessage(0x2B1, SessionChanged)" in src
      and "WTSRegisterSessionNotification" in src)
check("the Startup shortcut runs the script with AutoHotkey", "FileCreateShortcut(A_AhkPath" in src
      and re.search(r"^EnsureStartup\(\)", src, re.M) is not None)
check("starts and restarts are logged", 'lang-guard.log' in src and 'Note("started v' in src)
sys.exit(1 if fails else 0)
