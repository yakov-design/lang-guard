"""The detection rules: the Python copy (detection_model.py) must agree with the settings in
LangGuardCore.ahk, cases.tsv must be what the copy says today, and a few everyday sentences must
come out right. The real script is held to cases.tsv on Windows (tests/selftest.ahk)."""
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import detection_model as dm
import make_cases

fails = 0

def check(name, ok, detail=""):
    global fails
    print(("  ok    " if ok else "  FAIL  ") + name + ("" if ok else "  " + str(detail)))
    fails += 0 if ok else 1

core = open(os.path.join(dm.ROOT, "LangGuardCore.ahk"), encoding="utf-8").read()
for name in ("HEB_STRONG_RANK", "EN_STRONG_RANK", "HE_SURE_RANK", "EN_RARE_RANK", "EN_SURE_RANK",
             "HE_RARE_RANK", "THRESHOLD", "MAX_RUN"):
    m = re.search(r"^%s\s*:=\s*(\d+)" % name, core, re.M)
    check("%s is the same in both copies" % name, bool(m) and int(m.group(1)) == getattr(dm, name),
          m.group(1) if m else "missing")
block = re.search(r"en2he := Map\((.*?)\)\s*\n", core, re.S)
pairs = dict(re.findall(r'"([^"]+)","([^"]+)"', block.group(1))) if block else {}
check("the keyboard map is the same in both copies", pairs == dm.en2he)
m = re.search(r"static NEUT := '([^']*)'", core)
check("the shared-punctuation list is the same in both copies", bool(m) and m.group(1) == dm.NEUT, m and m.group(1))

current = open(os.path.join(HERE, "cases.tsv"), encoding="utf-8").read()
check("cases.tsv is up to date (python tests/make_cases.py)", current == make_cases.build())

def typed(text):
    t = dm.Tracker()
    return t, t.type(text)

def fixed(text, direction):
    t, _ = typed(text)
    t.fix(direction)
    return t.screen

check("a wrong-layout Hebrew word brings the bubble", typed("akuo ")[1] == "he")
check("two short Hebrew words bring it together", typed("tk nv ")[1] == "he")
check("wrong-layout English brings the bubble", typed("יקךךם ")[1] == "en")
check("correct English: no bubble", not any(typed(s)[1] for s in (
    "please call me back today ", "the meeting is at 5 with shmuel ", "marcus hannah ", "send it to github ")))
check("correct Hebrew: no bubble, also for words that spell English keys", not any(typed(s)[1] for s in (
    "בוא תמיד נשמע ", "קשר טוב ", "יקר מאוד ", "בשר כשר ")))
check("a fix changes only the wrong words", fixed("please send akuo kfuko ", "he") == "please send שלום לכולם ")
check("a number between the wrong words stays", fixed("nv vagv 5 cgrc ", "he") == "מה השעה 5 בערב ")
check("? and ! at the end of a word don't stop a fix", fixed("nv? fi' ,usv/ ", "he") == "מה? כן, תודה. ")
check("a capital typed with Shift on the Hebrew layout is fixed too", fixed("Hקךךם 'םרךג! ", "en") == "Hello world! ")
t, _ = typed("akuo ")
t.fix("he"); t.f10()
check("F10 after a fix takes it back", t.screen == "akuo " and "akuo" in t.dismissed)
check("and that word does not nag again", t.type("akuo ") == "")

print("%d failed" % fails)
sys.exit(1 if fails else 0)
