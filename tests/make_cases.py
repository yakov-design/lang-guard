"""Writes tests/cases.tsv from detection_model.py: the answers the real AutoHotkey script must
give too (tests/selftest.ahk checks them on Windows). Run after changing a rule:
    python tests/make_cases.py
Line kinds:  J <word> <dir> <score> <conv>      one word judged
             S <steps> <screen> <log> <buf>     typing played through; steps are split by |
                t=text  type it      b=N  Backspace N times    fix=he / fix=en  the bubble's fix
                f10     F10 with no bubble (convert, or undo the fix just made)
                dismiss=he  Esc on a bubble
"""
import os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import detection_model as dm

HAND_WORDS = """akuo kfuko tbh kt tk nv zv hello ear her car far shmuel Shmuel SHMUEL github gmail claude linet
akuo? akuo! "akuo" 5 12:30 2026 - tu,u fx; xu; don't it's i'm e-mail hello, ear, ear. at. www.google.com a.m.
user@mail.com abc123 x-ray q w a i to go do so of is the and you that was shabbat pesach mincha yakov
akuo' akuo/ nv? ,usv cxsr ctn, kvh,rtu, k t
יקךךם Hקךךם 'םרךג 'םרךג! קשר יקר בשר כשר שלום איק גםמ,א ןד אם ןא,ד טםו אישא שמג 'שד ןד, יקךךםת יקךךםץ
בוא תמיד נשמע בין ,ישמלד Tישמלד ימחה ב-5 מס' ג'ירף צ'ק ש א ןצ 5ק !שלום? ןכ דם עם גם""".split()

SCENARIOS = [
    "t=akuo ",
    "t=akuo |fix=he",
    "t=akuo |fix=he|f10",
    "t=akuo |fix=he|f10|t=akuo ",
    "t=akuo kfuko |fix=he",
    "t=please send akuo kfuko |fix=he",
    "t=I hurt my ear akuo kfuko|f10",
    "t=tbh mrhl ear |fix=he",
    "t=tk nv ",
    "t=tk nv |fix=he",
    "t=יקךךם 'םרךג |fix=en",
    "t=Hקךךם 'םרךג! |fix=en",
    "t=akuo kfuko |t=hello th|fix=he",
    "t=akuo kfuko |t=hello there |fix=he",
    "t=akuo  kfuko   |fix=he",
    "t=akuo |b=2|t=o kf|fix=he",
    "t=akuo kfuko |b=7|t=kfuko |fix=he",
    "t=the meeting is at 5 with shmuel ",
    "t=nv vagv 5 cgrc |fix=he",
    "t=call 2024 akuo |fix=he",
    "t=hello|f10",
    "t=hello|f10|f10",
    "t=hello world|f10",
    "t=שלום|f10",
    "t=e-mail|f10",
    "f10",
    "t=akuo |dismiss=he|t=akuo ",
    "t=akuo |dismiss=he|t=akuo kfuko ",
    "t=shabbat akuo ",
    "t=marcus hannah ",
    "t=קשר טוב ",
    "t=בוא תמיד נשמע ",
    "t=ןד אישא |fix=en",
    "t=is that |f10",
    "t=akuo kfuko |fix=he|t=nv |f10",
    "t=a b c d e f g h i j k l m n o p q r s t u v akuo |fix=he",
    "t=nv? fi' ,usv/ |fix=he",
]


def play(steps):
    t = dm.Tracker()
    log = []
    for st in steps.split("|"):
        if st.startswith("t="):
            log.append(t.type(st[2:]) or "-")
        elif st.startswith("b="):
            for _ in range(int(st[2:])):
                t.backspace()
            log.append("-")
        elif st.startswith("fix="):
            log.append("1" if t.fix(st[4:]) else "0")
        elif st == "f10":
            log.append("1" if t.f10() else "0")
        elif st.startswith("dismiss="):
            p = t.plan(st[8:])
            if p:
                t.dismissed.update(p["wrong"])
            t.buf, t.run, t.undo = "", [], None
            log.append("-")
        else:
            raise ValueError(st)
    return t.screen, ",".join(log), t.buf


def build():
    rnd = random.Random(7)
    heb = list(dm.heb_top)
    com = list(dm.common)
    eng = list(dm.all_eng)
    words = list(HAND_WORDS)
    words += heb[:400] + rnd.sample(heb, 700)
    words += [dm.map_word(w, dm.he2en) for w in heb[:400] + rnd.sample(heb, 700)]
    words += com[:300] + rnd.sample(com, 500)
    words += [dm.map_word(w, dm.en2he) for w in com[:300] + rnd.sample(com, 500) if w.isalpha()]
    words += rnd.sample(eng, 400)
    words += [dm.map_word(w, dm.en2he) for w in rnd.sample(eng, 300)]
    words += [w.capitalize() for w in rnd.sample(com, 60)] + [w + "," for w in rnd.sample(com, 60)]
    words += [w + "?" for w in rnd.sample(heb, 40)]
    lines, seen = [], set()
    for w in words:
        if not w or w in seen or "\t" in w or " " in w:
            continue
        seen.add(w)
        j = dm.judge(w)
        lines.append("J\t%s\t%s\t%d\t%s" % (w, j.dir, j.score, j.conv))
    for s in SCENARIOS:
        lines.append("S\t%s\t%s\t%s\t%s" % ((s,) + play(s)))
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    text = build()
    with open(os.path.join(HERE, "cases.tsv"), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("wrote %d cases" % text.count("\n"))
