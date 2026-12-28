"""LangGuard.ahk can't run on GitHub (it needs Windows + AutoHotkey), so this only catches the
mistakes an edit can leave behind: unbalanced braces/brackets, damaged Hebrew, a bad version."""
import io, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
fails = 0

def check(name, ok, detail=""):
    global fails
    print(("  ok    " if ok else "  FAIL  ") + name + ("" if ok else "  " + str(detail)))
    if not ok:
        fails += 1

def read(name):
    raw = open(os.path.join(HERE, *name.split("/")), "rb").read()
    text = raw.decode("utf-8", "replace")
    check("%s is valid UTF-8" % name, "\ufffd" not in text)
    check("%s has no byte-order mark" % name, not raw.startswith(b"\xef\xbb\xbf"))
    return text

def code_only(line):
    """The line without its "..." / '...' strings and its ; comment."""
    out, quote, i = [], None, 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == "`":
                i += 1                      # escaped character inside a string
            elif c == quote:
                quote = None
        elif c in "\"'":
            quote = c
        elif c == ";" and (i == 0 or line[i - 1] in " \t"):
            break
        else:
            out.append(c)
        i += 1
    return "".join(out), quote

def balanced(name, text):
    depth = {"{": 0, "(": 0, "[": 0}
    pairs = {"}": "{", ")": "(", "]": "["}
    bad_line = unclosed = None
    for n, line in enumerate(text.splitlines(), 1):
        code, quote = code_only(line)
        if quote and unclosed is None:
            unclosed = n
        for c in code:
            if c in depth:
                depth[c] += 1
            elif c in pairs:
                depth[pairs[c]] -= 1
                if depth[pairs[c]] < 0 and bad_line is None:
                    bad_line = n
    check("%s: every quote is closed on its line" % name, unclosed is None, "line %s" % unclosed)
    check("%s: no closing bracket without its opening one" % name, bad_line is None, "line %s" % bad_line)
    check("%s: braces, parentheses and brackets all close" % name, not any(depth.values()), depth)

main = read("LangGuard.ahk")
core = read("LangGuardCore.ahk")
for name, text in (("LangGuard.ahk", main), ("LangGuardCore.ahk", core),
                   ("tests/selftest.ahk", read("tests/selftest.ahk")), ("tests/e2e.ahk", read("tests/e2e.ahk"))):
    balanced(name, text)
src = main + "\n" + core
check("LangGuard.ahk includes the rules file", re.search(r"^#Include LangGuardCore\.ahk\s*$", main, re.M) is not None)

m = re.search(r'^VERSION := "(\d+\.\d+\.\d+)"', src, re.M)
check("VERSION looks like 1.2.3", bool(m))

# the Hebrew keyboard map: 22 letters + 5 final letters, each exactly once
block = re.search(r"en2he := Map\((.*?)\)\s*\n", src, re.S)
vals = re.findall(r'"([^"]+)","([^"]+)"', block.group(1)) if block else []
heb = [v for _, v in vals if "\u05d0" <= v <= "\u05ea"]
check("the keyboard map has all 27 Hebrew letters, once each", sorted(heb) == [chr(c) for c in range(0x5D0, 0x5EB)], len(heb))
check("no key appears twice in the keyboard map", len({k for k, _ in vals}) == len(vals))
check("the Hebrew question in the bubble is intact", "התכוונת לעברית?" in src)

for fn in ("KeyPressed", "CharTyped", "WordDone", "ResetState", "ShowBubble", "HideBubble", "DismissBubble",
           "ApplyFix", "UndoFix", "SwitchLayout", "SameWindow", "Note"):
    check("LangGuard.ahk defines %s once" % fn, len(re.findall(r"^%s\(.*\) \{" % fn, main, re.M)) == 1)
for fn in ("LoadDicts", "Judge", "Trigger", "TrackChar", "TrackBackspace", "EndWord", "PlanFix", "CommitFix",
           "TakeUndo", "ManualDir", "PickLayout", "ValidHebrew", "NearEnglish", "KnownEnglish", "MapWord", "KeyLen"):
    check("LangGuardCore.ahk defines %s once" % fn, len(re.findall(r"^%s\(.*\) \{" % fn, core, re.M)) == 1)
    check("%s is not defined a second time in LangGuard.ahk" % fn, not re.search(r"^%s\(.*\) \{" % fn, main, re.M))

# every function the script calls exists (a call to a missing one only fails when it runs)
BUILTIN = set("""Abs Buffer Chr ControlGetFocus CoordMode CaretGetPos DirCreate DllCall Download EnvGet ExitApp
FileAppend FileCopy FileCreateShortcut FileDelete FileGetShortcut FileGetSize FileInstall FileMove FileRead
Format FormatTime GetKeyName GetKeyState Gui InStr InputHook InstallKeybdHook InstallMouseHook Integer IsObject
Map MonitorGetCount MonitorGetWorkArea MouseGetPos MsgBox NumGet OnError OnMessage Ord PostMessage RegExMatch
RegExReplace Run Send SendText SetTimer SetWorkingDir SoundPlay StrLen StrLower SubStr TrayTip Trim WinExist
WinGetPos Loop if while for return switch case catch try else and or not global static Persistent""".split())
defined = set(re.findall(r"^(\w+)\(.*\) \{", src, re.M))
called = set()
for line in src.splitlines():
    code, _ = code_only(line)
    called.update(re.findall(r"(?<![.\w])([A-Za-z_]\w*)\(", code))
missing = sorted(called - defined - BUILTIN)
check("every function that is called exists", not missing, missing)
check("the word lists are all there", all(os.path.getsize(os.path.join(HERE, f)) > 50000
      for f in ("common_english.txt", "all_english.txt", "common_hebrew.txt")))
check("the compiled build carries the Hebrew list too", 'FileInstall("common_hebrew.txt"' in main)

print("%d failed" % fails)
sys.exit(1 if fails else 0)
