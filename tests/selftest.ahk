#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn VarUnset, StdOut
; ============================================================
;  Runs the real rules (LangGuardCore.ahk) through every line of cases.tsv.
;  On the PC: double-click this file, then read selftest-result.txt beside it.
;  At GitHub it runs on Windows for every pull request (.github/workflows/ahk-tests.yml).
;  Exit code 0 = all passed.
; ============================================================
#Include %A_ScriptDir%\..\LangGuardCore.ahk

out := ""
fails := 0
total := 0
root := A_ScriptDir "\.."

Check(name, ok, detail := "") {
    global out, fails, total
    total += 1
    if !ok {
        fails += 1
        if fails <= 60
            out .= "FAIL  " name "  " detail "`n"
    }
}

Check("the three word lists load", LoadDicts(root),
    common.Count " / " allEng.Count " / " hebTop.Count)
Check("the Hebrew list is read as Hebrew", hebTop.Has("שלום") && hebTop.Has("לא"))

; ---- every case line ----
Loop Parse FileRead(A_ScriptDir "\cases.tsv", "UTF-8"), "`n", "`r" {
    if A_LoopField = ""
        continue
    f := StrSplit(A_LoopField, "`t")
    if f[1] == "J" {
        j := Judge(f[2])
        got := j.dir "|" j.score "|" j.conv
        want := f[3] "|" f[4] "|" f[5]
        Check("word " f[2], got == want, "got " got "  want " want)
    } else if f[1] == "S" {
        r := Play(f[2])
        got := r.screen "|" r.log "|" r.buf
        want := f[3] "|" f[4] "|" f[5]
        Check("typing " f[2], got == want, "got [" got "]  want [" want "]")
    }
}

; plays the steps of an S line against a pretend screen
Play(steps) {
    global buf, wordRun, dismissed, undo
    ResetTracker()
    dismissed := Map()
    screen := "", log := ""
    for st in StrSplit(steps, "|") {
        res := "-"
        if SubStr(st, 1, 2) == "t=" {
            d := ""
            Loop Parse SubStr(st, 3) {
                screen .= A_LoopField
                d := TrackChar(A_LoopField)
            }
            if d != ""
                res := d
        } else if SubStr(st, 1, 2) == "b=" {
            Loop Integer(SubStr(st, 3)) {
                screen := SubStr(screen, 1, -1)
                TrackBackspace()
            }
        } else if SubStr(st, 1, 4) == "fix=" {
            dir := SubStr(st, 5)
            p := PlanFix(dir)
            res := "0"
            if IsObject(p) {
                screen := SubStr(screen, 1, StrLen(screen) - p.n) p.text
                CommitFix(p, dir)
                res := "1"
            }
        } else if st == "f10" {
            res := "0"
            if IsObject(undo) {
                u := TakeUndo()
                screen := SubStr(screen, 1, StrLen(screen) - u.n) u.text
                res := "1"
            } else {
                dir := ManualDir()
                p := dir = "" ? 0 : PlanFix(dir, true)
                if IsObject(p) {
                    screen := SubStr(screen, 1, StrLen(screen) - p.n) p.text
                    CommitFix(p, dir)
                    res := "1"
                }
            }
        } else if SubStr(st, 1, 8) == "dismiss=" {
            p := PlanFix(SubStr(st, 9))
            if IsObject(p)
                for w in p.wrong
                    dismissed[w] := 1
            ResetTracker()
        }
        log .= (log = "" ? "" : ",") res
    }
    return {screen: screen, log: log, buf: buf}
}

; ---- things the case file can't say ----
smile := Chr(0x1F600)
Check("an emoji is one Backspace", KeyLen("a" smile "b") = 3, KeyLen("a" smile "b"))
ResetTracker()
TrackChar("a"), TrackChar(smile)
TrackBackspace()
Check("Backspace removes a whole emoji from the word", buf == "a", buf)
ResetTracker()

heb := 0x040D040D, us := 0x04090409, uk := 0x08090809
Check("picks the Hebrew layout", PickLayout([us, heb], 0x0D) = heb)
Check("picks the English layout the PC has (UK)", PickLayout([heb, uk], 0x09) = uk)
Check("no layout of that language = 0", PickLayout([us], 0x0D) = 0)

out .= (total - fails) " of " total " checks passed`n"
try FileDelete(A_ScriptDir "\selftest-result.txt")
FileAppend(out, A_ScriptDir "\selftest-result.txt", "UTF-8")
try FileAppend(out, "*", "UTF-8")
ExitApp(fails ? 1 : 0)
