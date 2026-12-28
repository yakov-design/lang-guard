#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent
SetWorkingDir A_ScriptDir
CoordMode("Caret", "Screen")
CoordMode("Mouse", "Screen")

; ============================================================
;  Lang-Guard v2 - Hebrew/English wrong-layout typing detector
;  Watches what you type. If it looks like you forgot to switch
;  the keyboard language, a bubble pops up near the caret:
;     F10 (or click)  = fix ALL the wrong words AND switch layout
;     Esc / click elsewhere = dismiss
;  F10 also works any time on the words just typed (LangOver-style),
;  and F10 straight after a fix takes it back.
;  Runs as AutoHotkey64 + this script. The rules are in LangGuardCore.ahk.
; ============================================================

; ---------- config ----------
VERSION := "1.5.0"
;@Ahk2Exe-SetVersion %A_PriorLine~U)^(.+"){1}(.+)".*$~$2%
;@Ahk2Exe-SetProductName Lang-Guard
;@Ahk2Exe-SetDescription Lang-Guard - Hebrew/English wrong-layout typing fixer
;@Ahk2Exe-SetCompanyName Holy Estates
UPDATE_BASE := "https://raw.githubusercontent.com/yakov-design/lang-guard/main/latest"
BUBBLE_MS := 8000     ; bubble auto-hide

OnError(LogError)
LogError(e, mode) {
    static lastTip := 0
    try FileAppend(A_Now "  " e.Message " @ " e.File ":" e.Line "`n", A_ScriptDir "\error.log")
    if A_TickCount - lastTip > 600000 || !lastTip {     ; say so on screen, at most every 10 minutes
        lastTip := A_TickCount
        try TrayTip("Lang-Guard", "Lang-Guard hit a problem. Details are in error.log, next to LangGuard.ahk.")
    }
    return 1
}

; ---------- start with Windows (script) ----------
; The compiled exe is blocked on Yakov's PC, so the old Startup shortcut (to LangGuard.exe) never
; started anything. Run as a script, Lang-Guard points that shortcut at AutoHotkey + this script.
EnsureStartup()
EnsureStartup() {
    if A_IsCompiled
        return
    lnk := A_Startup "\Lang-Guard.lnk"
    target := "", args := ""
    try {                      ; no shortcut yet = an error here, and t / a stay without a value
        FileGetShortcut(lnk, &t,, &a)
        target := t, args := a
    }
    if (target = A_AhkPath && InStr(args, A_ScriptFullPath))
        return
    try {
        FileCreateShortcut(A_AhkPath, lnk, A_ScriptDir, '"' A_ScriptFullPath '"', "Lang-Guard HE/EN wrong-layout detector")
        Note("Startup shortcut now starts " A_ScriptFullPath " with AutoHotkey (was: " (target = "" ? "none" : target) ")")
    } catch as e {
        Note("couldn't set the Startup shortcut: " e.Message)
    }
}

; ---------- first-run self-install (lets people just download the exe from GitHub) ----------
InstallSelf()
InstallSelf() {
    dest := EnvGet("LOCALAPPDATA") "\Lang-Guard"
    if !A_IsCompiled || A_ScriptDir = dest
        return
    r := MsgBox("Install Lang-Guard so it starts automatically with Windows?`n`nYes = install + auto-start (recommended)`nNo = just run it this once", "Lang-Guard", "YesNo Iconi")
    if r != "Yes"
        return
    DirCreate(dest)
    try {
        FileCopy(A_ScriptFullPath, dest "\LangGuard.exe", 1)
    } catch {   ; target exe is locked = already installed and running
        MsgBox("Lang-Guard is already installed and running on this computer.", "Lang-Guard", "Iconi T5")
        ExitApp
    }
    FileCreateShortcut(dest "\LangGuard.exe", A_Startup "\Lang-Guard.lnk",,, "Lang-Guard HE/EN wrong-layout detector")
    Run('"' dest '\LangGuard.exe"')
    ExitApp
}

; ---------- the rules: layout maps, judging a word, planning a fix ----------
#Include LangGuardCore.ahk

; ---------- word lists (FileInstall embeds them when compiled to .exe) ----------
dictDir := A_ScriptDir
if A_IsCompiled {
    dictDir := A_Temp "\Lang-Guard"
    DirCreate(dictDir)
    FileInstall("common_english.txt", dictDir "\common_english.txt", 1)
    FileInstall("all_english.txt", dictDir "\all_english.txt", 1)
    FileInstall("common_hebrew.txt", dictDir "\common_hebrew.txt", 1)
}
if !LoadDicts(dictDir) {
    Note("word lists missing in " dictDir)
    MsgBox("Lang-Guard can't find its word lists in`n" dictDir "`n`nIt needs common_english.txt, all_english.txt and common_hebrew.txt next to LangGuard.ahk. Without them it can't check your typing.", "Lang-Guard", "Icon!")
}

; ---------- state (the typed words themselves live in LangGuardCore.ahk) ----------
pending := 0          ; {dir, wrong} while a bubble is up
bubble := 0
paused := false
soundOn := true
lastWin := 0          ; the window the remembered words were typed in

; ---------- tray ----------
A_IconTip := "Lang-Guard - HE/EN layout watcher"
A_TrayMenu.Insert("1&", "Pause detection", TogglePause)
A_TrayMenu.Insert("2&", "Sound", ToggleSound)
A_TrayMenu.Check("Sound")
TogglePause(*) {
    global paused
    paused := !paused
    ResetState()
    A_TrayMenu.ToggleCheck("Pause detection")
    TrayTip("Lang-Guard", paused ? "Detection paused" : "Detection resumed")
}
ToggleSound(*) {
    global soundOn
    soundOn := !soundOn
    A_TrayMenu.ToggleCheck("Sound")
}

; ---------- keyboard hook ----------
; L0 = no length limit. Without it the hook ends by itself after 1023 typed characters, and
; Lang-Guard went quiet after a while of typing (found Dec 2026). OnEnd + a timer bring it back
; whatever else stops it. I1 = don't watch keys that AutoHotkey itself sends: a fix's own
; Backspaces and retyped words must not be counted as typing.
ih := InputHook("V L0 I1")
ih.OnChar := CharTyped
ih.KeyOpt("{Backspace}{Enter}{NumpadEnter}{Tab}{Escape}{Left}{Right}{Up}{Down}{Home}{End}{Delete}{PgUp}{PgDn}", "N")
ih.KeyOpt("{vk41}{vk56}{vk58}{vk59}{vk5A}", "N")   ; A V X Y Z - only to notice Ctrl+A / paste / cut / redo / undo
ih.OnKeyDown := KeyPressed
ih.OnEnd := HookEnded
ih.Start()
Note("started v" VERSION " (" (A_IsCompiled ? "exe" : "AutoHotkey script") ")")
SetTimer(RestartHook, 10000)      ; check every 10 s that typing is still being watched
refreshing := false

HookEnded(ihk) {
    global refreshing
    if !refreshing
        Note("typing watch stopped (" ihk.EndReason "), starting it again")
    SetTimer(RestartHook, -500)
}

RestartHook(*) {
    global ih
    try {
        if !ih.InProgress
            ih.Start()
    } catch as e {
        Note("couldn't restart the typing watch: " e.Message)
    }
}

; After sleep or unlocking the PC, Windows can drop a program's keyboard watch without telling it.
; Put it back fresh each time.
OnMessage(0x218, PowerChanged)                ; WM_POWERBROADCAST
OnMessage(0x2B1, SessionChanged)              ; WM_WTSSESSION_CHANGE
try DllCall("Wtsapi32\WTSRegisterSessionNotification", "Ptr", A_ScriptHwnd, "UInt", 0)

PowerChanged(wParam, lParam, msg, hwnd) {
    if (wParam = 7 || wParam = 18)            ; resumed from sleep
        SetTimer(RefreshHooks, -3000)
}

SessionChanged(wParam, lParam, msg, hwnd) {
    if (wParam = 2 || wParam = 8)             ; console reconnected / PC unlocked
        SetTimer(RefreshHooks, -2000)
}

RefreshHooks(*) {
    global ih, refreshing
    Note("back from sleep or lock: refreshing the keyboard watch")
    refreshing := true
    try ih.Stop()
    try InstallKeybdHook(true, true)          ; uninstall + reinstall Windows' keyboard hook
    try InstallMouseHook(true, true)
    ResetState()
    try ih.Start()
    refreshing := false
}

; One line per start / restart in lang-guard.log next to the script, so the next problem shows why.
Note(text) {
    try FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") "  " text "`n", A_ScriptDir "\lang-guard.log", "UTF-8")
}

CharTyped(ihk, ch) {
    global paused
    if paused
        return
    SameWindow()
    if (Ord(ch) < 32)   ; control chars
        return
    dir := TrackChar(ch)
    if ch = " "
        WordDone(dir)
}

; a word just ended. dir = "he"/"en" when the recent words look like the wrong layout
WordDone(dir) {
    global pending, wordRun
    if dir != "" {
        ShowBubble(dir)
        return
    }
    ; a bubble is up and the user keeps typing: refresh its preview and timer, unless the new
    ; word looks right as typed (then the bubble just runs out)
    if IsObject(pending) && wordRun.Length && Judge(wordRun[wordRun.Length].typed).score >= 0
        ShowBubble(pending.dir)
}

; The remembered words belong to the window they were typed in. After Alt+Tab to another window
; a fix would backspace over text that was never typed there, so start fresh.
SameWindow() {
    global lastWin
    hw := 0
    try hw := WinExist("A")
    if hw != lastWin {
        ResetState()
        lastWin := hw
    }
}

KeyPressed(ihk, vk, sc) {
    global pending, paused, undo
    if paused
        return
    SameWindow()
    if (vk = 0x41 || vk = 0x56 || vk = 0x58 || vk = 0x59 || vk = 0x5A) {
        ; a plain letter is handled by CharTyped. With Ctrl it is select-all / paste / cut / redo /
        ; undo: the text changed in a way we can't follow, so forget the words typed so far.
        if GetKeyState("Ctrl")
            ResetState()
        return
    }
    key := GetKeyName(Format("vk{:X}", vk))
    switch key {
        case "Backspace":
            if GetKeyState("Ctrl") {       ; Ctrl+Backspace deletes a whole word - can't follow it
                ResetState()
                return
            }
            if TrackBackspace()            ; deleted back into an earlier word
                HideBubble()
        case "Escape":
            if IsObject(pending)
                DismissBubble()            ; Esc = Dismiss: don't nag about these words again this session
            ResetState()
        default:           ; Enter / Tab / arrows / Home / End / Delete - text sent or caret moved
            ResetState()
    }
}

~LButton:: {
    global bubble
    MouseGetPos(,, &win)
    if IsObject(bubble) && win = bubble.Hwnd
        return              ; clicking the bubble itself
    ResetState()
}

ResetState() {
    ResetTracker()
    HideBubble()
}

; ---------- bubble ----------
ShowBubble(dir) {
    global bubble, pending, BUBBLE_MS, soundOn
    p := PlanFix(dir)
    if !IsObject(p)
        return
    preview := p.preview
    if StrLen(preview) > 45
        preview := SubStr(preview, 1, 45) "..."
    hadBubble := IsObject(bubble)
    HideBubble()
    pending := {dir: dir, wrong: p.wrong}
    bubble := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 +Border")  ; E0x08000000 = never steals focus
    bubble.BackColor := "C2902C"   ; Holy Estates gold
    bubble.MarginX := 16
    bubble.MarginY := 12
    bubble.SetFont("s13 bold cWhite", "Segoe UI")
    bubble.AddText(, dir = "he" ? "התכוונת לעברית?" : "Did you mean English?")
    bubble.SetFont("s12 norm cFFF3D6", "Segoe UI")
    bubble.AddText("xm", preview)
    bubble.SetFont("s10 norm cDefault", "Segoe UI")
    fixBtn := bubble.AddButton("xm w170 h32", dir = "he" ? "החלף ותקן  (F10)" : "Switch && fix  (F10)")
    fixBtn.OnEvent("Click", BubbleFix)
    dis := bubble.AddButton("x+10 w110 h32", "Dismiss (Esc)")
    dis.OnEvent("Click", (*) => DismissBubble())
    GetTypingPos(&x, &y, &topY)
    bubble.Show("Hide")                       ; create first to learn its size
    WinGetPos(,, &bw, &bh, bubble.Hwnd)
    wl := 0, wt := 0, wr := A_ScreenWidth, wb := A_ScreenHeight
    try {
        Loop MonitorGetCount() {
            MonitorGetWorkArea(A_Index, &ml, &mt, &mr, &mb)
            if (x >= ml && x < mr && y >= mt && y < mb) {
                wl := ml, wt := mt, wr := mr, wb := mb
                break
            }
        }
    }
    if x + bw > wr
        x := wr - bw - 8
    if x < wl
        x := wl + 8
    if y + bh > wb                            ; no room below - flip above the field/caret
        y := topY - bh - 10
    if y < wt
        y := wt + 8
    bubble.Show(Format("x{} y{} NoActivate", x, y))
    if soundOn && !hadBubble
        SoundPlay("*48")
    SetTimer(HideBubble, 0)
    SetTimer(HideBubble, -BUBBLE_MS)
}

; best-effort screen position of the text caret; topY = top of the anchor (for flipping above)
GetTypingPos(&x, &y, &topY) {
    x := "", y := "", topY := ""
    if CaretGetPos(&cx, &cy) && (cx || cy) {
        x := cx + 10, y := cy + 30, topY := cy - 8
        return
    }
    ; focused control's rectangle (safe, no COM) - good when the text field is small
    try {
        hwnd := ControlGetFocus("A")
        if hwnd {
            rect := Buffer(16, 0)
            if DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", rect) {
                l := NumGet(rect, 0, "Int"), t := NumGet(rect, 4, "Int")
                b := NumGet(rect, 12, "Int")
                if (b - t) < 220 {          ; small field: show just below it
                    x := l + 12, y := b + 8, topY := t - 8
                    return
                }
            }
        }
    }
    MouseGetPos(&mx, &my)
    x := mx + 10, y := my + 24, topY := my - 8
}

DismissBubble(*) {
    global pending, dismissed
    if IsObject(pending)
        for w in pending.wrong         ; every word that looked wrong, not only the last one typed
            dismissed[w] := 1
    HideBubble()
}

HideBubble(*) {
    global bubble, pending
    if IsObject(bubble) {
        bubble.Destroy()
        bubble := 0
    }
    pending := 0
}

; ---------- fixing ----------
; Retype the wrong words on the other layout and switch the keyboard to it.
; force = F10 with no bubble: the newest word is converted whatever it looks like.
ApplyFix(dir, force := false) {
    HideBubble()
    p := PlanFix(dir, force)
    if !IsObject(p)
        return false
    Send("{BS " p.n "}")
    SendText(p.text)
    SwitchLayout(dir)
    CommitFix(p, dir)      ; our own typing is not seen by the hook (I1), so record it here
    return true
}

BubbleFix(*) {
    global pending
    if IsObject(pending)
        ApplyFix(pending.dir)
}

; F10 straight after a fix takes it back: the text and the keyboard language as they were
UndoFix() {
    u := TakeUndo()
    if !IsObject(u)
        return
    Send("{BS " u.n "}")
    SendText(u.text)
    SwitchLayout(u.dir = "he" ? "en" : "he")
}

; Switch to the Hebrew / English layout this PC already has. Only when it has none of that
; language is the standard one loaded (loading always would add US English to a PC that uses
; another English keyboard).
SwitchLayout(dir) {
    hkl := 0
    try {
        n := DllCall("GetKeyboardLayoutList", "Int", 0, "Ptr", 0)
        if n > 0 {
            b := Buffer(n * A_PtrSize, 0)
            n := DllCall("GetKeyboardLayoutList", "Int", n, "Ptr", b)
            list := []
            Loop n
                list.Push(NumGet(b, (A_Index - 1) * A_PtrSize, "Ptr"))
            hkl := PickLayout(list, dir = "he" ? 0x0D : 0x09)
        }
    }
    if !hkl
        hkl := DllCall("LoadKeyboardLayout", "Str", dir = "he" ? "0000040d" : "00000409", "UInt", 1, "Ptr")
    ; WM_INPUTLANGCHANGEREQUEST - target the focused control; fall back to the window
    focused := 0
    try focused := ControlGetFocus("A")
    try {
        if focused
            PostMessage(0x50, 0, hkl, focused)
        else
            PostMessage(0x50, 0, hkl, , "A")
    }
}

; F10 = apply the bubble's fix; straight after a fix = take it back; otherwise convert the words
; just typed (LangOver-style). With nothing typed, F10 goes to the program as usual.
$F10:: {
    global pending, undo, paused
    if IsObject(pending) {
        ApplyFix(pending.dir)
        return
    }
    if IsObject(undo) {
        UndoFix()
        return
    }
    dir := paused ? "" : ManualDir()
    if dir = ""
        Send("{F10}")
    else
        ApplyFix(dir, true)
}

; ---------- self-update (compiled exe only) ----------
if A_IsCompiled {
    try FileDelete(A_ScriptFullPath ".old")      ; leftover from a previous update
    SetTimer(CheckUpdate, 6 * 3600 * 1000)       ; re-check every 6 hours
    SetTimer(() => CheckUpdate(), -30000)        ; first check 30s after start
}

CheckUpdate() {
    global VERSION, UPDATE_BASE
    if !A_IsCompiled
        return
    tmp := A_Temp "\Lang-Guard"
    DirCreate(tmp)
    try {
        Download(UPDATE_BASE "/version.txt?nocache=" A_Now, tmp "\version.txt")
        latest := Trim(FileRead(tmp "\version.txt"))
        if latest = "" || latest = VERSION || !RegExMatch(latest, "^[\d.]+$")
            return
        newExe := tmp "\LangGuard-" latest ".exe"
        Download(UPDATE_BASE "/LangGuard.exe?nocache=" A_Now, newExe)
        if FileGetSize(newExe) < 1000000       ; sanity: a real build is several MB
            return
        old := A_ScriptFullPath ".old"
        try FileDelete(old)
        FileMove(A_ScriptFullPath, old, 1)     ; a running exe can be renamed, not overwritten
        FileCopy(newExe, A_ScriptFullPath, 1)
        TrayTip("Lang-Guard", "Updated to v" latest)
        Run('"' A_ScriptFullPath '"')
        ExitApp
    }
}

TrayTip("Lang-Guard", "Watching for wrong-language typing. F10 fixes what you just typed. (v" VERSION ")")
