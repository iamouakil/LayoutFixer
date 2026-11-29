#Requires AutoHotkey v2.0
#SingleInstance Force

; ===== SETTINGS =====
; Arabic (101) = 00000401 | Arabic AZERTY (102) = 00020401
ARABIC_KLID := "00000401"
; English US = 00000409 | French AZERTY = 0000040C
LATIN_KLID  := "0000040C"
; Hotkey: Ctrl+Shift+Space (change the line below to use another)
; ====================

arHkl := DllCall("LoadKeyboardLayout", "Str", ARABIC_KLID, "UInt", 0, "Ptr")
laHkl := DllCall("LoadKeyboardLayout", "Str", LATIN_KLID, "UInt", 0, "Ptr")
arMap := BuildMap(arHkl)   ; character -> [scan code (physical key), shift state]
laMap := BuildMap(laHkl)

^+Space::FixText()

FixText() {
    KeyWait "Ctrl"
    KeyWait "Shift"
    saved := ClipboardAll()
    A_Clipboard := ""
    Send "^c"
    if !ClipWait(0.5) {
        A_Clipboard := saved
        TrayTip "Select the text first.", "Layout Fixer"
        return
    }
    text := A_Clipboard

    ; Mostly Arabic characters -> convert Arabic to Latin, otherwise Latin to Arabic
    RegExReplace(text, "[\x{0600}-\x{06FF}]", "", &arCount)
    total := StrLen(RegExReplace(text, "\s"))
    if (arCount * 2 >= total)
        fixed := Convert(text, arMap, laHkl)
    else
        fixed := Convert(text, laMap, arHkl)

    A_Clipboard := fixed
    Send "^v"
    Sleep 150
    A_Clipboard := saved
}

; Keys are matched by PHYSICAL position (scan code), not by virtual key,
; because virtual key codes differ between layouts.
BuildMap(hkl) {
    m := Map()
    buf := Buffer(32, 0)
    for shift in [0, 1] {
        ks := Buffer(256, 0)
        if shift
            NumPut("UChar", 0x80, ks, 0x10)   ; VK_SHIFT down
        Loop 0xDF {
            vk := A_Index + 0x1F
            if (vk >= 0x60 && vk <= 0x6F)     ; skip the numpad
                continue
            sc := DllCall("MapVirtualKeyEx", "UInt", vk, "UInt", 0, "Ptr", hkl, "UInt")
            if !sc
                continue
            ; flag 4 = do not change keyboard state (dead keys)
            n := DllCall("ToUnicodeEx", "UInt", vk, "UInt", sc, "Ptr", ks, "Ptr", buf, "Int", 8, "UInt", 4, "Ptr", hkl)
            if (n >= 1 || n = -1) {
                ch := StrGet(buf, (n < 0) ? 1 : n, "UTF-16")
                if !m.Has(ch)
                    m[ch] := [sc, shift]
            }
        }
    }
    return m
}

KeyToChar(sc, shift, hkl) {
    buf := Buffer(32, 0)
    ks := Buffer(256, 0)
    if shift
        NumPut("UChar", 0x80, ks, 0x10)
    vk := DllCall("MapVirtualKeyEx", "UInt", sc, "UInt", 3, "Ptr", hkl, "UInt")   ; scan code -> virtual key in the target layout
    if !vk
        return ""
    n := DllCall("ToUnicodeEx", "UInt", vk, "UInt", sc, "Ptr", ks, "Ptr", buf, "Int", 8, "UInt", 4, "Ptr", hkl)
    if (n >= 1 || n = -1)
        return StrGet(buf, (n < 0) ? 1 : n, "UTF-16")
    return ""
}

Convert(text, fromMap, toHkl) {
    out := ""
    i := 1
    len := StrLen(text)
    while (i <= len) {
        two := SubStr(text, i, 2)
        one := SubStr(text, i, 1)
        if (StrLen(two) = 2 && fromMap.Has(two)) {
            key := fromMap[two], matched := two, i += 2
        } else if fromMap.Has(one) {
            key := fromMap[one], matched := one, i += 1
        } else {
            out .= one, i += 1
            continue
        }
        ch := KeyToChar(key[1], key[2], toHkl)
        out .= (ch = "") ? matched : ch
    }
    return out
}
