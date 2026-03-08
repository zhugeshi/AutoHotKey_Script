#Requires AutoHotkey v2.0
#SingleInstance Force
#UseHook

Persistent
DetectHiddenWindows 1
InstallKeybdHook
SetStoreCapsLockMode 0

global checkTimeout := 500
global HKL_ZH := DllCall("LoadKeyboardLayoutW", "Str", "00000804", "UInt", 0x101, "Ptr")
global __imeBusy := false

; Esc -> English (keep Esc original behavior)
~Esc::
{
    if __imeBusy
        return
    SwitchToEnglish()
}

; Left Shift -> English (only when pressed alone)
~LShift Up::
{
    if __imeBusy
        return
    if (A_PriorKey != "LShift" && A_PriorKey != "Shift")
        return
    SwitchToEnglish()
}

; Right Shift -> Chinese (only when pressed alone)
~RShift Up::
{
    if __imeBusy
        return
    if (A_PriorKey != "RShift" && A_PriorKey != "Shift")
        return
    SwitchToChinese()
}

SwitchToEnglish() {
    ForceImeMode(0)
}

SwitchToChinese() {
    ForceImeMode(1)
}

ForceImeMode(mode) {
    global __imeBusy, HKL_ZH
    __imeBusy := true
    try {
        hwnd := IME.GetFocusedWindow()
        if !hwnd
            return

        if (mode = 1) && HKL_ZH && !IsChineseLayout(hwnd) {
            IME.SetKeyboardLayout(HKL_ZH, hwnd)
            Sleep 20
        }

        ; Primary path: InputTip-style DLL switching.
        IME.SetInputMode(mode, hwnd)
        Sleep 30

        ; Fallback path: simulated key toggle.
        if (IME.GetInputMode(hwnd) != mode) {
            SendInput(mode ? "{RShift}" : "{LShift}")
            Sleep 30

            ; Secondary fallback: Ctrl+Space toggle.
            if (IME.GetInputMode(hwnd) != mode) {
                SendInput("^{Space}")
                Sleep 30
            }
        }
    } finally {
        __imeBusy := false
    }
}

IsChineseLayout(hwnd) {
    hkl := IME.GetKeyboardLayout(hwnd)
    langID := hkl & 0xFFFF
    return langID = 0x0804 ; zh-CN
        || langID = 0x0404 ; zh-TW
        || langID = 0x0C04 ; zh-HK
        || langID = 0x1004 ; zh-SG
        || langID = 0x1404 ; zh-MO
}

class IME {
    static GetInputMode(hwnd := this.GetFocusedWindow()) {
        if (!this.GetOpenStatus(hwnd))
            return 0
        return this.GetConversionMode(hwnd) & 1
    }

    static SetInputMode(mode, hwnd := this.GetFocusedWindow()) {
        if mode {
            this.SetOpenStatus(1, hwnd)
            switch this.GetKeyboardLayout(hwnd) {
                case 0x08040804:
                    this.SetConversionMode(1025, hwnd)
                case 0x04110411:
                    this.SetConversionMode(9, hwnd)
            }
        } else {
            this.SetOpenStatus(0, hwnd)
        }
    }

    static GetOpenStatus(hwnd := this.GetFocusedWindow()) {
        global checkTimeout
        try {
            DllCall("SendMessageTimeoutW"
                , "Ptr", DllCall("imm32\ImmGetDefaultIMEWnd", "Ptr", hwnd, "Ptr")
                , "UInt", 0x283
                , "Ptr", 0x5
                , "Ptr", 0
                , "UInt", 0
                , "UInt", checkTimeout
                , "Ptr*", &status := 0)
            return status
        } catch {
            return 0
        }
    }

    static SetOpenStatus(status, hwnd := this.GetFocusedWindow()) {
        global checkTimeout
        try {
            DllCall("SendMessageTimeoutW"
                , "Ptr", DllCall("imm32\ImmGetDefaultIMEWnd", "Ptr", hwnd, "Ptr")
                , "UInt", 0x283
                , "Ptr", 0x6
                , "Ptr", status
                , "UInt", 0
                , "UInt", checkTimeout
                , "Ptr*", 0)
        }
    }

    static GetConversionMode(hwnd := this.GetFocusedWindow()) {
        global checkTimeout
        try {
            DllCall("SendMessageTimeoutW"
                , "Ptr", DllCall("imm32\ImmGetDefaultIMEWnd", "Ptr", hwnd, "Ptr")
                , "UInt", 0x283
                , "Ptr", 0x1
                , "Ptr", 0
                , "UInt", 0
                , "UInt", checkTimeout
                , "Ptr*", &mode := 0)
            return mode
        } catch {
            return 0
        }
    }

    static SetConversionMode(mode, hwnd := this.GetFocusedWindow()) {
        global checkTimeout
        try {
            DllCall("SendMessageTimeoutW"
                , "Ptr", DllCall("imm32\ImmGetDefaultIMEWnd", "Ptr", hwnd, "Ptr")
                , "UInt", 0x283
                , "Ptr", 0x2
                , "Ptr", mode
                , "UInt", 0
                , "UInt", checkTimeout
                , "Ptr*", 0)
        }
    }

    static GetKeyboardLayout(hwnd := this.GetFocusedWindow()) {
        return DllCall("GetKeyboardLayout"
            , "UInt", DllCall("GetWindowThreadProcessId", "Ptr", hwnd, "Ptr", 0, "UInt")
            , "Ptr")
    }

    static SetKeyboardLayout(hkl, hwnd := this.GetFocusedWindow()) {
        SendMessage(0x50, 1, hkl, , "ahk_id " hwnd)
    }

    static GetFocusedWindow() {
        if foreHwnd := WinExist("A") {
            guiThreadInfo := Buffer(A_PtrSize == 8 ? 72 : 48)
            NumPut("UInt", guiThreadInfo.Size, guiThreadInfo)
            DllCall("GetGUIThreadInfo"
                , "UInt", DllCall("GetWindowThreadProcessId", "Ptr", foreHwnd, "Ptr", 0, "UInt")
                , "Ptr", guiThreadInfo)
            if focusedHwnd := NumGet(guiThreadInfo, A_PtrSize == 8 ? 16 : 12, "Ptr")
                return focusedHwnd
            return foreHwnd
        }
        return 0
    }
}
