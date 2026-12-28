"""A Python copy of the rules in LangGuardCore.ahk (Judge, Trigger, the typing tracker, PlanFix).

Why a copy: AutoHotkey only runs on Windows. This copy is what `measure_detection.py` scores
against real Hebrew and English word lists, and what writes `cases.tsv`. On Windows (GitHub),
`selftest.ahk` then makes the real script answer every line of `cases.tsv` the same way, so the
two can't drift apart. Change a rule in both files, then run `python tests/make_cases.py`.
"""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

EN_KEYS = "qwertyuiopasdfghjkl;'zxcvbnm,./"
HE_KEYS = "/'קראטוןםפשדגכעיחלךף,זסבהנמצתץ."
en2he = dict(zip(EN_KEYS, HE_KEYS))
he2en = {v: k for k, v in en2he.items()}

HEB = "\u05d0-\u05ea"
NEUT = "0-9!?:\"*+=@#$%&~_\\-"      # the same character on both keyboard layouts
HEB_STRONG_RANK = 3000              # a short Hebrew word counts alone only if it is this common
EN_STRONG_RANK = 3000               # same for a short English word
HE_SURE_RANK, EN_RARE_RANK = 1000, 2000   # "tk": a top Hebrew word (אל) but a rare English one
EN_SURE_RANK, HE_RARE_RANK = 1000, 10000  # the same the other way round
THRESHOLD = 2                       # points needed for a bubble
MAX_RUN = 20


def _load(name):
    d = {}
    with open(os.path.join(ROOT, name), encoding="utf-8") as f:
        for i, line in enumerate(f, 1):
            w = line.strip().lower()
            if w and w not in d:
                d[w] = i
    return d


common = _load("common_english.txt")      # word -> rank (1 = most frequent)
all_eng = _load("all_english.txt")
heb_top = _load("common_hebrew.txt")


def map_word(w, m):
    out = []
    for c in w:
        if c not in m:
            return ""
        out.append(m[c])
    return "".join(out)


def valid_hebrew(h):
    """Could this be Hebrew? Final letters only at the end, no regular מנצפכ at the end."""
    core = re.sub("[^%s]+$" % HEB, "", h)
    if not core:
        return False
    if len(core) > 1 and re.search("[םןץףך]", core[:-1]):
        return False
    if re.search("[מנצפכ]$", core):
        return False
    return True


def near_english(w):
    n = len(w)
    if n < 3:
        return False
    letters = "abcdefghijklmnopqrstuvwxyz"
    for i in range(n):
        if w[:i] + w[i + 1:] in common:
            return True
        if i < n - 1:
            t = w[:i] + w[i + 1] + w[i] + w[i + 2:]
            if t != w and t in common:
                return True
    for i in range(n):
        for c in letters:
            s = w[:i] + c + w[i + 1:]
            if s != w and s in common:
                return True
    for i in range(n + 1):
        for c in letters:
            if w[:i] + c + w[i:] in common:
                return True
    return False


def known_english(core):
    """A common English word, or one with 's / n't / 're ... on the end."""
    if core in common:
        return True
    m = re.fullmatch(r"([a-z]+)'(s|t|re|ve|ll|d|m)", core)
    if m:
        b = m.group(1)
        return b in common or (b.endswith("n") and b[:-1] in common)
    return False


class J:
    __slots__ = ("dir", "score", "conv")

    def __init__(self, d="", s=0, c=""):
        self.dir, self.score, self.conv = d, s, c


def judge(w):
    """dir: "he" = typed on the English layout (would become Hebrew), "en" = typed on the Hebrew
    layout, "*" = only digits/shared punctuation, "" = can't tell. score: 2 = surely the wrong
    layout, 1 = maybe, 0 = no idea, -1 = looks right as typed. conv: the other-layout text
    ("" = can't be converted)."""
    m = re.fullmatch("([%s]*)(.*?)([%s]*)" % (NEUT, NEUT), w, re.S)
    lead, body, trail = m.group(1), m.group(2), m.group(3)
    if body == "":
        return J("*", 0, w)
    if re.search("[%s]" % HEB, body):
        if not re.fullmatch("[%sA-Z',./]+" % HEB, body):
            return J()
        conv = "".join(he2en.get(c, c) for c in body)
        r = J("en", 0, lead + conv + trail)
        caps = bool(re.search("[A-Z]", body))
        ecore = re.sub("^[.,;'/]+|[.,;'/]+$", "", conv).lower()
        hcore = re.sub("^[,.'/]+|[,.'/]+$", "", body)
        if len(ecore) < 2:
            return r
        in_heb = (not caps) and hcore in heb_top
        valid = (not caps) and valid_hebrew(hcore)
        if known_english(ecore):
            if in_heb:                               # a word in both languages: go by how common
                rare_he = heb_top[hcore] > HE_RARE_RANK and common.get(ecore, 1) <= EN_SURE_RANK
                r.score = 1 if rare_he else 0
            elif (not valid) or len(ecore) >= 4 or common.get(ecore, 1) <= EN_STRONG_RANK:
                r.score = 2
            else:
                r.score = 1
        elif ecore in all_eng:
            r.score = -1 if in_heb else (1 if valid else 2)
        else:
            r.score = -1 if (in_heb or valid) else 1
        return r
    lw = body.lower()
    if not re.fullmatch("[a-z',./;]+", lw) or not re.search("[a-z]", lw):
        return J()
    conv = map_word(lw, en2he)
    r = J("he", 0, lead + conv + trail)
    core = re.sub("^[',./;]+|[',./;]+$", "", lw)
    hcore = re.sub("^[,.]+|[,.]+$", "", conv)
    if body != lw:                                   # capitals: typed as English on purpose
        r.score = -1 if (core in all_eng or known_english(core)) else 0
        return r
    if known_english(core):
        r.score = -1
        if hcore in heb_top and lw in (core, core + ";", core + "'", core + "/"):   # a word in both languages
            if len(core) <= 2 and heb_top[hcore] <= HE_SURE_RANK and common.get(core, 1) > EN_RARE_RANK:
                r.score = 1
            elif len(core) <= 3:
                r.score = 0
        return r
    if hcore in heb_top:
        weak = core in all_eng or (len(hcore) < 4 and heb_top[hcore] > HEB_STRONG_RANK)
        r.score = 1 if weak else 2
    elif core in all_eng:
        r.score = -1
    elif len(hcore) > 2 and not valid_hebrew(hcore):
        r.score = -1
    elif (len(lw) >= 4 and "q" not in lw and "w" not in lw and valid_hebrew(hcore)
          and not near_english(core)):
        r.score = 1
    return r


def key_len(s):
    """Backspaces needed to delete s (a character outside the BMP is one Backspace)."""
    return len(s)        # Python counts such a character once already


class Rec:
    __slots__ = ("typed", "had_space", "pad")

    def __init__(self, typed, had_space, pad=0):
        self.typed, self.had_space, self.pad = typed, had_space, pad

    def copy(self):
        return Rec(self.typed, self.had_space, self.pad)


class Tracker:
    """What Lang-Guard remembers about the words just typed, plus a pretend screen."""

    def __init__(self):
        self.buf = ""
        self.run = []
        self.dismissed = set()
        self.screen = ""
        self.undo = None

    # ---- typing ----
    def type(self, text):
        """Type text; returns the bubble direction after the last character ("" = none)."""
        out = ""
        for ch in text:
            self.screen += ch
            self.undo = None
            if ch == " ":
                out = self.end_word(True)
            else:
                self.buf += ch
                out = ""
        return out

    def end_word(self, had_space):
        w, self.buf = self.buf, ""
        if w == "":
            if self.run:
                self.run[-1].pad += 1
            return ""
        self.run.append(Rec(w, had_space))
        if len(self.run) > MAX_RUN:
            self.run.pop(0)
        return self.trigger()

    def backspace(self):
        self.screen = self.screen[:-1]
        self.undo = None
        if self.buf != "":
            self.buf = self.buf[:-1]
            return
        if not self.run:
            return
        last = self.run[-1]
        if last.pad > 0:
            last.pad -= 1
        else:
            self.run.pop()
            self.buf = last.typed if last.had_space else last.typed[:-1]

    # ---- detection ----
    def trigger(self):
        if not self.run:
            return ""
        newest = self.run[-1].typed
        j = judge(newest)
        if j.score <= 0 or newest in self.dismissed:
            return ""
        total = 0
        for rec in reversed(self.run):
            k = judge(rec.typed)
            if k.dir == "*":
                continue
            if k.dir != j.dir or k.score < 0:
                break
            if rec.typed not in self.dismissed:
                total += k.score
            if total >= THRESHOLD:
                return j.dir
        return ""

    # ---- fixing ----
    def plan(self, direction, force=False):
        """What a fix would do: (first word index, last converted index, backspaces, text) or None."""
        pushed = False
        if self.buf != "":
            self.run.append(Rec(self.buf, False))
            self.buf = ""
            pushed = True
        js = [judge(r.typed) for r in self.run]

        def can_fix(i):
            return js[i].conv != "" and js[i].dir in (direction, "*") and js[i].score >= 0

        # the newest word that looks wrong (F10 with no bubble: simply the newest word)
        p = len(self.run) - 1
        if force:
            ok = p >= 0 and js[p].conv != "" and js[p].dir == direction
        else:
            while p >= 0 and not (can_fix(p) and js[p].score > 0 and js[p].dir == direction):
                p -= 1
            ok = p >= 0
        start = end = p
        if ok:
            while end + 1 < len(self.run) and can_fix(end + 1):
                end += 1
            while start - 1 >= 0 and can_fix(start - 1):
                start -= 1
            # words before the first one that looks wrong stay as they are
            while start < p and js[start].score <= 0:
                start += 1
        if not ok:
            if pushed:
                self.buf = self.run.pop().typed
            return None
        n, text, orig, after = 0, "", "", []
        for i in range(start, len(self.run)):
            rec = self.run[i]
            out = js[i].conv if i <= end else rec.typed
            gap = (1 + rec.pad) if rec.had_space else 0
            n += key_len(rec.typed) + gap
            text += out + " " * gap
            orig += rec.typed + " " * gap
            after.append(Rec(out, rec.had_space, rec.pad))
        return {"start": start, "end": end, "n": n, "text": text, "orig": orig, "after": after,
                "wrong": [self.run[i].typed for i in range(start, end + 1) if js[i].score > 0]}

    def fix(self, direction, force=False):
        p = self.plan(direction, force)
        if p is None:
            return False
        before = [r.copy() for r in self.run]
        self.screen = self.screen[:len(self.screen) - p["n"]] + p["text"]
        self.run = self.run[:p["start"]] + p["after"]
        self.buf = ""
        if self.run and not self.run[-1].had_space:
            self.buf = self.run.pop().typed
        self.undo = {"n": key_len(p["text"]), "text": p["orig"], "run": before, "wrong": p["wrong"]}
        return True

    def f10(self):
        """F10 with no bubble: undo the fix just made, else convert what was just typed."""
        if self.undo:
            u, self.undo = self.undo, None
            self.screen = self.screen[:len(self.screen) - u["n"]] + u["text"]
            self.run, self.buf = u["run"], ""
            if self.run and not self.run[-1].had_space:
                self.buf = self.run.pop().typed
            self.dismissed.update(u["wrong"])
            return True
        newest = self.buf if self.buf != "" else (self.run[-1].typed if self.run else "")
        if newest == "":
            return False
        direction = "en" if re.search("[%s]" % HEB, newest) else "he"
        return self.fix(direction, force=True)
