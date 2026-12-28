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

raw = open(os.path.join(HERE, "LangGuard.ahk"), "rb").read()
check("the script is valid UTF-8", True) if not raw.decode("utf-8", "replace").count("\ufffd") else check("the script is valid UTF-8", False)
src = raw.decode("utf-8", "replace")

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

depth = {"{": 0, "(": 0, "[": 0}
pairs = {"}": "{", ")": "(", "]": "["}
bad_line = unclosed = None
for n, line in enumerate(src.splitlines(), 1):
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
check("every quote is closed on its line", unclosed is None, "line %s" % unclosed)
check("no closing bracket without its opening one", bad_line is None, "line %s" % bad_line)
check("braces, parentheses and brackets all close", not any(depth.values()), depth)

m = re.search(r'^VERSION := "(\d+\.\d+\.\d+)"', src, re.M)
check("VERSION looks like 1.2.3", bool(m))

# the Hebrew keyboard map: 22 letters + 5 final letters, each exactly once
block = re.search(r"en2he := Map\((.*?)\)\s*\n", src, re.S)
vals = re.findall(r'"([^"]+)","([^"]+)"', block.group(1)) if block else []
heb = [v for _, v in vals if "\u05d0" <= v <= "\u05ea"]
check("the keyboard map has all 27 Hebrew letters, once each", sorted(heb) == [chr(c) for c in range(0x5D0, 0x5EB)], len(heb))
check("no key appears twice in the keyboard map", len({k for k, _ in vals}) == len(vals))
check("the Hebrew question in the bubble is intact", "התכוונת לעברית?" in src)

for fn in ("KeyPressed", "CharTyped", "WordDone", "FlagWord", "ConvertFor", "BuildFix", "ApplyFix", "ResetState", "HideBubble", "DismissBubble"):
    check("function %s is defined once" % fn, len(re.findall(r"^%s\(.*\) \{" % fn, src, re.M)) == 1)

print("%d failed" % fails)
sys.exit(1 if fails else 0)
