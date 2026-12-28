; ============================================================
;  Lang-Guard core: the rules, with no windows, keys or sounds.
;  LangGuard.ahk includes this file; tests\selftest.ahk includes it too and runs every line of
;  tests\cases.tsv through it (on Windows at GitHub, on every pull request).
;  tests\detection_model.py is a Python copy of these rules. Change a rule in BOTH, then run
;  `python tests/make_cases.py`.
; ============================================================

; ---------- layout maps (standard SI-1452 Hebrew) ----------
en2he := Map(
    "q","/", "w","'", "e","ק", "r","ר", "t","א", "y","ט", "u","ו", "i","ן", "o","ם", "p","פ",
    "a","ש", "s","ד", "d","ג", "f","כ", "g","ע", "h","י", "j","ח", "k","ל", "l","ך", ";","ף", "'",",",
    "z","ז", "x","ס", "c","ב", "v","ה", "b","נ", "n","מ", "m","צ", ",","ת", ".","ץ", "/",".")
he2en := Map()
for k, v in en2he
    he2en[v] := k

; ---------- tuning ----------
HEB_STRONG_RANK := 3000   ; a short Hebrew word counts alone only if it is this common
EN_STRONG_RANK  := 3000   ; same for a short English word
HE_SURE_RANK := 1000      ; "tk" (2 letters): a top Hebrew word (אל) but a rare English one
EN_RARE_RANK := 2000
EN_SURE_RANK := 1000      ; the same the other way round
HE_RARE_RANK := 10000
THRESHOLD := 2            ; points needed for a bubble (a sure word = 2, a maybe = 1)
MAX_RUN := 20             ; how many recent words to remember for multi-word fixing

; ---------- word lists: word -> rank (1 = most frequent). Filled by LoadDicts ----------
common := Map()           ; ~10k frequent English words
allEng := Map()           ; ~370k English words
hebTop := Map()           ; ~49k frequent Hebrew words

; ---------- what was just typed ----------
buf := ""                 ; current word being typed
wordRun := []             ; recent words this burst: {typed, hadSpace, pad}
dismissed := Map()        ; words the user dismissed - don't nag again this session
undo := 0                 ; the fix just made, so F10 pressed again takes it back

LoadDicts(dir) {
    global common, allEng, hebTop
    common := LoadDict(dir "\common_english.txt")
    allEng := LoadDict(dir "\all_english.txt")
    hebTop := LoadDict(dir "\common_hebrew.txt")
    return common.Count && allEng.Count && hebTop.Count
}

LoadDict(f) {
    d := Map()
    d.CaseSense := false
    try {
        n := 0
        Loop Parse FileRead(f, "UTF-8"), "`n", "`r" {
            line := Trim(A_LoopField)
            if line = ""
                continue
            n += 1
            if !d.Has(line)
                d[line] := n
        }
    }
    return d
}

MapWord(w, m) {
    out := ""
    Loop Parse w {
        if !m.Has(A_LoopField)
            return ""
        out .= m[A_LoopField]
    }
    return out
}

; structurally possible Hebrew? final letters (םןץףך) only at the end, no regular מנצפכ at the end
ValidHebrew(h) {
    core := RegExReplace(h, "[^\x{05D0}-\x{05EA}]+$", "")
    if core = ""
        return false
    if StrLen(core) > 1 && RegExMatch(SubStr(core, 1, -1), "[םןץףך]")
        return false
    if RegExMatch(SubStr(core, -1), "[מנצפכ]")
        return false
    return true
}

; within one edit (typo distance) of a common English word?
NearEnglish(w) {
    global common
    n := StrLen(w)
    if n < 3
        return false
    letters := "abcdefghijklmnopqrstuvwxyz"
    Loop n {
        i := A_Index
        if common.Has(SubStr(w, 1, i-1) SubStr(w, i+1))          ; deletion
            return true
        if i < n {                                                ; transposition
            t := SubStr(w, 1, i-1) SubStr(w, i+1, 1) SubStr(w, i, 1) SubStr(w, i+2)
            if t != w && common.Has(t)
                return true
        }
    }
    Loop n {
        i := A_Index
        Loop Parse letters {                                      ; substitution
            s := SubStr(w, 1, i-1) A_LoopField SubStr(w, i+1)
            if s != w && common.Has(s)
                return true
        }
    }
    Loop n + 1 {
        i := A_Index
        Loop Parse letters {                                      ; insertion
            if common.Has(SubStr(w, 1, i-1) A_LoopField SubStr(w, i))
                return true
        }
    }
    return false
}

; a common English word, or one with 's / n't / 're ... on the end
KnownEnglish(core) {
    global common
    if common.Has(core)
        return true
    if RegExMatch(core, "^([a-z]+)'(s|t|re|ve|ll|d|m)$", &m) {
        b := m[1]
        return common.Has(b) || (SubStr(b, -1) = "n" && common.Has(SubStr(b, 1, -1)))
    }
    return false
}

; Judge one typed word. Returns {dir, score, conv}:
;   dir   "he" = typed on the English layout (would become Hebrew), "en" = typed on the Hebrew
;         layout, "*" = only digits / punctuation that is the same on both, "" = can't tell
;   score 2 = surely the wrong layout, 1 = maybe, 0 = no idea, -1 = looks right as typed
;   conv  the same keys on the other layout ("" = can't be converted)
Judge(w) {
    global en2he, he2en, common, allEng, hebTop
    global HEB_STRONG_RANK, EN_STRONG_RANK, HE_SURE_RANK, EN_RARE_RANK, EN_SURE_RANK, HE_RARE_RANK
    static NEUT := '0-9!?:"*+=@#$%&~_\-'      ; the same character on both keyboard layouts
    r := {dir: "", score: 0, conv: ""}
    if !RegExMatch(w, "s)^([" NEUT "]*)(.*?)([" NEUT "]*)$", &m)
        return r
    lead := m[1], body := m[2], trail := m[3]
    if body = "" {
        r.dir := "*", r.conv := w
        return r
    }
    if RegExMatch(body, "[\x{05D0}-\x{05EA}]") {
        ; ---- typed on the HEBREW layout (capital Latin letters = Shift on that layout) ----
        if !RegExMatch(body, "^[\x{05D0}-\x{05EA}A-Z',./]+$")
            return r
        conv := ""
        Loop Parse body
            conv .= he2en.Has(A_LoopField) ? he2en[A_LoopField] : A_LoopField
        r.dir := "en", r.conv := lead conv trail
        caps := RegExMatch(body, "[A-Z]") > 0
        ecore := StrLower(RegExReplace(conv, "^[.,;'/]+|[.,;'/]+$"))
        hcore := RegExReplace(body, "^[,.'/]+|[,.'/]+$")
        if StrLen(ecore) < 2
            return r
        inHeb := !caps && hebTop.Has(hcore)
        valid := !caps && ValidHebrew(hcore)
        if KnownEnglish(ecore) {
            erank := common.Has(ecore) ? common[ecore] : 1
            if inHeb                                  ; a word in both languages: go by how common
                r.score := (hebTop[hcore] > HE_RARE_RANK && erank <= EN_SURE_RANK) ? 1 : 0
            else if !valid || StrLen(ecore) >= 4 || erank <= EN_STRONG_RANK
                r.score := 2
            else
                r.score := 1
        } else if allEng.Has(ecore)
            r.score := inHeb ? -1 : (valid ? 1 : 2)
        else
            r.score := (inHeb || valid) ? -1 : 1
        return r
    }
    ; ---- typed on the ENGLISH layout ----
    lw := StrLower(body)
    if !RegExMatch(lw, "^[a-z',./;]+$") || !RegExMatch(lw, "[a-z]")
        return r
    conv := MapWord(lw, en2he)
    r.dir := "he", r.conv := lead conv trail
    core := RegExReplace(lw, "^[',./;]+|[',./;]+$")
    hcore := RegExReplace(conv, "^[,.]+|[,.]+$")
    if !(body == lw) {                                ; capitals: typed as English on purpose
        r.score := (allEng.Has(core) || KnownEnglish(core)) ? -1 : 0
        return r
    }
    if KnownEnglish(core) {
        r.score := -1
        if hebTop.Has(hcore) && (lw == core || lw == core ";" || lw == core "'" || lw == core "/") {   ; a word in both languages
            erank := common.Has(core) ? common[core] : 1
            if StrLen(core) <= 2 && hebTop[hcore] <= HE_SURE_RANK && erank > EN_RARE_RANK
                r.score := 1
            else if StrLen(core) <= 3
                r.score := 0
        }
        return r
    }
    if hebTop.Has(hcore)
        r.score := (allEng.Has(core) || (StrLen(hcore) < 4 && hebTop[hcore] > HEB_STRONG_RANK)) ? 1 : 2
    else if allEng.Has(core)
        r.score := -1
    else if StrLen(hcore) > 2 && !ValidHebrew(hcore)
        r.score := -1
    else if StrLen(lw) >= 4 && !InStr(lw, "q") && !InStr(lw, "w") && ValidHebrew(hcore) && !NearEnglish(core)
        r.score := 1
    return r
}

; Backspaces needed to delete s (an emoji is two units in memory but one Backspace)
KeyLen(s) {
    return StrLen(RegExReplace(s, "s).", "x"))
}

Spaces(n) {
    return n > 0 ? Format("{:" n "}", "") : ""
}

; ---------- tracking what is typed ----------
ResetTracker() {
    global buf, wordRun, undo
    buf := "", wordRun := [], undo := 0
}

; a character was typed. Returns the bubble direction ("he"/"en") when a word just ended and the
; recent words look like the wrong layout, else ""
TrackChar(ch) {
    global buf, undo
    undo := 0
    if ch = " "
        return EndWord(true)
    buf .= ch
    return ""
}

EndWord(hadSpace) {
    global buf, wordRun, MAX_RUN
    w := buf
    buf := ""
    if w = "" {
        if wordRun.Length          ; extra space - remember it for accurate backspacing
            wordRun[wordRun.Length].pad += 1
        return ""
    }
    wordRun.Push({typed: w, hadSpace: hadSpace, pad: 0})
    if wordRun.Length > MAX_RUN
        wordRun.RemoveAt(1)
    return Trigger()
}

; Backspace was pressed. Returns true when it deleted back into an earlier word.
TrackBackspace() {
    global buf, wordRun, undo
    undo := 0
    if buf != "" {
        buf := RegExReplace(buf, "s).$")
        return false
    }
    ; Nothing left in the current word, so this Backspace deleted into what was typed before it.
    ; Keep the count exact: a later fix backspaces exactly what is on screen.
    if !wordRun.Length
        return false
    last := wordRun[wordRun.Length]
    if last.pad > 0
        last.pad -= 1              ; one of the extra spaces
    else {
        wordRun.Pop()              ; the previous word is being typed again
        buf := last.hadSpace ? last.typed : RegExReplace(last.typed, "s).$")
    }
    return true
}

; bubble now? Adds up the evidence of the newest words, back to the first one that looks right.
Trigger() {
    global wordRun, dismissed, THRESHOLD
    if !wordRun.Length
        return ""
    newest := wordRun[wordRun.Length].typed
    j := Judge(newest)
    if j.score <= 0 || dismissed.Has(newest)
        return ""
    total := 0
    i := wordRun.Length
    while i >= 1 {
        t := wordRun[i].typed
        k := Judge(t)
        i -= 1
        if k.dir = "*"
            continue
        if k.dir != j.dir || k.score < 0
            break
        if !dismissed.Has(t)
            total += k.score
        if total >= THRESHOLD
            return j.dir
    }
    return ""
}

CanFix(j, dir) {
    return j.conv != "" && (j.dir = dir || j.dir = "*") && j.score >= 0
}

; What a fix would do, without doing it. 0 = nothing to fix. Else:
;   {lo, hi: first and last word converted, n: Backspaces, text: what to type instead,
;    orig: what is on screen now, after: the word records afterwards, wrong: the words that
;    looked wrong, preview: the converted words}
; force = F10 with no bubble: the newest word is converted whatever it looks like.
; A word still being typed counts too. Words typed after the wrong ones that look right
; (the user switched layout and carried on) are put back exactly as typed.
PlanFix(dir, force := false) {
    global buf, wordRun
    pushed := false
    if buf != "" {
        wordRun.Push({typed: buf, hadSpace: false, pad: 0})
        buf := "", pushed := true
    }
    js := []
    for rec in wordRun
        js.Push(Judge(rec.typed))
    ; the newest word that looks wrong (F10 with no bubble: simply the newest word)
    at := wordRun.Length
    if force
        ok := at >= 1 && js[at].conv != "" && js[at].dir = dir
    else {
        while at >= 1 && !(CanFix(js[at], dir) && js[at].score > 0 && js[at].dir = dir)
            at -= 1
        ok := at >= 1
    }
    lo := at, hi := at
    if ok {
        while hi < wordRun.Length && CanFix(js[hi+1], dir)
            hi += 1
        while lo > 1 && CanFix(js[lo-1], dir)
            lo -= 1
        ; words before the first one that looks wrong stay as they are
        while lo < at && js[lo].score <= 0
            lo += 1
    }
    if !ok {
        if pushed
            buf := wordRun.Pop().typed
        return 0
    }
    p := {lo: lo, hi: hi, n: 0, text: "", orig: "", after: [], wrong: [], preview: ""}
    i := lo
    while i <= wordRun.Length {
        rec := wordRun[i]
        out := i <= hi ? js[i].conv : rec.typed
        gap := rec.hadSpace ? 1 + rec.pad : 0
        p.n += KeyLen(rec.typed) + gap
        p.text .= out Spaces(gap)
        p.orig .= rec.typed Spaces(gap)
        p.after.Push({typed: out, hadSpace: rec.hadSpace, pad: rec.pad})
        if i <= hi {
            p.preview .= (p.preview = "" ? "" : " ") out
            if js[i].score > 0
                p.wrong.Push(rec.typed)
        }
        i += 1
    }
    return p
}

; the fix was typed on screen: remember the new words, and how to take the fix back
CommitFix(p, dir) {
    global buf, wordRun, undo
    before := []
    for rec in wordRun
        before.Push({typed: rec.typed, hadSpace: rec.hadSpace, pad: rec.pad})
    while wordRun.Length >= p.lo
        wordRun.Pop()
    for rec in p.after
        wordRun.Push(rec)
    buf := ""
    if wordRun.Length && !wordRun[wordRun.Length].hadSpace
        buf := wordRun.Pop().typed
    undo := {n: KeyLen(p.text), text: p.orig, run: before, wrong: p.wrong, dir: dir}
}

; take the last fix back. Returns {n, text, dir} to type, or 0 when there is nothing to undo.
; The words go on the "don't nag" list: the user just said they were right.
TakeUndo() {
    global buf, wordRun, undo, dismissed
    if !IsObject(undo)
        return 0
    u := undo
    undo := 0
    wordRun := u.run
    buf := ""
    if wordRun.Length && !wordRun[wordRun.Length].hadSpace
        buf := wordRun.Pop().typed
    for w in u.wrong
        dismissed[w] := 1
    return u
}

; which way would F10 convert what was just typed? "" = nothing typed
ManualDir() {
    global buf, wordRun
    newest := buf != "" ? buf : (wordRun.Length ? wordRun[wordRun.Length].typed : "")
    if newest = ""
        return ""
    return RegExMatch(newest, "[\x{05D0}-\x{05EA}]") ? "en" : "he"
}

; the installed keyboard layout for a language (primary language id: Hebrew 0x0D, English 0x09)
PickLayout(list, primary) {
    for h in list
        if (h & 0x3FF) = primary
            return h
    return 0
}
