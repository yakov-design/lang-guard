"""Score the detection rules against real word-frequency lists (not a test: it downloads the
lists). Usage: python tests/measure_detection.py
Lists: OpenSubtitles 2018 word counts from github.com/hermitdave/FrequencyWords (he_full, en_50k).
Prints how soon a bubble shows on wrong-layout typing and how many false bubbles on correct text."""
import functools, os, random, re, sys, tempfile, urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import detection_model as dm

dm.near_english = functools.lru_cache(None)(dm.near_english)
dm.judge = functools.lru_cache(None)(dm.judge)
BASE = "https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/"


def load(path, pattern, limit):
    cache = os.path.join(tempfile.gettempdir(), "lang-guard-" + path.replace("/", "-"))
    if not os.path.exists(cache):
        urllib.request.urlretrieve(BASE + path, cache)
    out = []
    for line in open(cache, encoding="utf-8"):
        p = line.split()
        if len(p) == 2 and re.fullmatch(pattern, p[0]):
            out.append((p[0], int(p[1])))
        if len(out) >= limit:
            break
    return [w for w, _ in out], [c for _, c in out]


def bubble_after(words):
    t = dm.Tracker()
    for i, w in enumerate(words, 1):
        if t.type(w + " "):
            return i
    return 0


def main():
    random.seed(1)
    he = load("he/he_full.txt", "[\u05d0-\u05ea]+", 300000)
    en = load("en/en_50k.txt", "[a-z']+", 50000)
    for label, (ws, cs), m in (("Hebrew typed on the English layout", he, dm.he2en),
                               ("English typed on the Hebrew layout", en, dm.en2he)):
        n, first = 3000, {}
        for _ in range(n):
            k = bubble_after([dm.map_word(w, m) for w in random.choices(ws, cs, k=6)])
            first[k] = first.get(k, 0) + 1
        cum, parts = 0, []
        for i in range(1, 7):
            cum += first.get(i, 0)
            parts.append("%d: %.0f%%" % (i, 100 * cum / n))
        print(label + " - bubble by word number  " + "  ".join(parts))
    for label, (ws, cs) in (("correct Hebrew", he), ("correct English", en)):
        n, bad, which = 100000, 0, {}
        toks = random.choices(ws, cs, k=n)
        for i in range(0, n, 10):
            t = dm.Tracker()
            for w in toks[i:i + 10]:
                if t.type(w + " "):
                    bad += 1
                    which[w] = which.get(w, 0) + 1
        print("%s - false bubbles per 1000 words: %.2f  %s" % (
            label, 1000 * bad / n, sorted(which.items(), key=lambda x: -x[1])[:15]))


if __name__ == "__main__":
    main()
