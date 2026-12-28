#Requires AutoHotkey v2.0
#SingleInstance Force
; ============================================================
;  The whole thing for real: starts LangGuard.ahk, types into a test box with real key presses,
;  and reads what ends up in the box. Result in e2e-result.txt beside this file.
;  Exit code 0 = all passed. It closes the Lang-Guard it started (and, because Lang-Guard is
;  single-instance, any Lang-Guard that was already running: start yours again afterwards).
; ============================================================
SetWorkingDir A_ScriptDir
out := ""
fails := 0
root := A_ScriptDir "\.."
logFile := root "\lang-guard.log"

Check(name, ok, detail := "") {
    global out, fails
    out .= (ok ? "ok    " : "FAIL  ") name (ok ? "" : "  " detail) "`n"
    if !ok
        fails += 1
}
Finish() {
    global out, fails, pid
    try ProcessClose(pid)
    try FileDelete(A_ScriptDir "\e2e-result.txt")
    FileAppend(out, A_ScriptDir "\e2e-result.txt", "UTF-8")
    try FileAppend(out, "*", "UTF-8")
    ExitApp(fails ? 1 : 0)
}
BubbleUp() {
    global pid
    return WinExist("ahk_class AutoHotkeyGUI ahk_pid " pid) != 0
}
WaitBubble(want, ms := 3000) {
    t := A_TickCount
    while A_TickCount - t < ms {
        if BubbleUp() = want
            return true
        Sleep(50)
    }
    return false
}
Clear() {
    global ed
    Send("{Enter}")            ; makes Lang-Guard forget the words so far
    Sleep(150)
    ed.Value := ""
    ; a fix switches the box to Hebrew; the test types on the English layout
    try PostMessage(0x50, 0, DllCall("LoadKeyboardLayout", "Str", "00000409", "UInt", 1, "Ptr"), ed)
    Sleep(250)
}

try FileDelete(logFile)
pid := 0
Run('"' A_AhkPath '" "' root '\LangGuard.ahk"',,, &pid)
started := false
Loop 150 {                      ; the word lists take a few seconds to load
    Sleep(200)
    try started := InStr(FileRead(logFile, "UTF-8"), "started v") > 0
    if started
        break
}
Check("Lang-Guard starts (lang-guard.log says so)", started)
if !started
    Finish()

g := Gui("+AlwaysOnTop", "Lang-Guard test box")
ed := g.AddEdit("w600 h120")
g.Show()
WinActivate(g.Hwnd)
Check("the test box is in front", WinWaitActive(g.Hwnd,, 3) != 0)
ed.Focus()
SendLevel(1)                    ; Lang-Guard ignores AutoHotkey's ordinary (level 0) typing
SendMode("Event")
SetKeyDelay(15, 5)

; 1. wrong-layout Hebrew: bubble, F10 fixes, F10 again takes it back
Send("akuo kfuko ")
Check("a bubble shows after 'akuo kfuko '", WaitBubble(true))
Send("{F10}")
Sleep(700)
Check("F10 fixes both words", ed.Value == "שלום לכולם ", "box: [" ed.Value "]")
Check("the bubble is gone after the fix", WaitBubble(false))
Send("{F10}")
Sleep(700)
Check("F10 again takes the fix back", ed.Value == "akuo kfuko ", "box: [" ed.Value "]")

; 2. correct English: no bubble
Clear()
Send("please call me back today ")
Sleep(600)
Check("no bubble on correct English", !BubbleUp())

; 3. only the wrong words change
Clear()
Send("please send tbh mrhl ")
Check("a bubble shows after English + wrong words", WaitBubble(true))
Send("{F10}")
Sleep(700)
Check("the English words stay", ed.Value == "please send אני צריך ", "box: [" ed.Value "]")

; 4. Backspace across a space, then F10 on a word still being typed
Clear()
Send("akuo {BS}{BS}o kf")
Send("{F10}")
Sleep(700)
Check("exact after Backspace across a space", ed.Value == "שלום לכ", "box: [" ed.Value "]")

; 5. still watching after more than 1023 typed characters
Clear()
SetKeyDelay(2, 1)
Loop 60
    Send("the quick brown fox ")
Sleep(300)
Clear()
SetKeyDelay(15, 5)
Send("cxsr dnur ")
Check("still watching after 1200 characters", WaitBubble(true))
Send("{Esc}")
Check("Esc closes the bubble", WaitBubble(false))

; 6. Dismissed words don't nag again
Clear()
Send("cxsr dnur ")
Sleep(600)
Check("dismissed words don't bring the bubble back", !BubbleUp())

; 7. English typed on the Hebrew layout (sent as the Hebrew characters it produces)
Clear()
Send("{Text}יקךךם 'םרךג ")
Check("a bubble shows for English typed in Hebrew", WaitBubble(true))
Send("{F10}")
Sleep(700)
Check("it becomes English", ed.Value == "hello world ", "box: [" ed.Value "]")

; 8. correct Hebrew, including words whose keys spell English ones: no bubble
Clear()
Send("{Text}בוא תמיד נשמע קשר טוב ")
Sleep(600)
Check("no bubble on correct Hebrew", !BubbleUp())

; 9. words typed in another window are not touched by a fix here
Clear()
Send("vhuo")
g2 := Gui("+AlwaysOnTop", "Lang-Guard test box 2")
ed2 := g2.AddEdit("w600 h120")
g2.Show("y40")
WinActivate(g2.Hwnd)
WinWaitActive(g2.Hwnd,, 3)
ed2.Focus()
Sleep(200)
Send("abc vhuo")
Send("{F10}")
Sleep(700)
Check("F10 fixes only what was typed in this window", ed2.Value == "abc היום", "box 2: [" ed2.Value "]")
Check("the other window keeps its text", ed.Value == "vhuo", "box 1: [" ed.Value "]")

Finish()
