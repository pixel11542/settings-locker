#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon

; Configuration
global ReenableSeconds := 60
global IsBlocked := true
global BlockGui := ""
global PassField := ""
global ReenableTimeLeft := 0
global StatusText := ""
global SubmitBtn := ""
global IsTrackerVisible := false
global SavedPasswordHash := ""
global SetupGui := ""
global NewPassField := ""

; Check if a password hash already exists in the Registry
try {
    SavedPasswordHash := RegRead("HKEY_CURRENT_USER\Software\SettingsBlock", "PasswordHash")
} catch {
    SavedPasswordHash := ""
}

; If no password is found, run the setup phase first
if (SavedPasswordHash == "") {
    CreateSetupWindow()
} else {
    CreateSetupWindow()

}

; =========================================================================
; SETUP PHASE WINDOW
; =========================================================================
CreateSetupWindow() {
    global SetupGui, NewPassField
    SetupGui := Gui("+AlwaysOnTop -MaximizeBox -MinimizeBox", "Initial Setup")
    SetupGui.SetFont("s10", "Segoe UI")
    SetupGui.Add("Text", "w340 Center y15", "Set your master password to block Settings/Control Panel:")
    
    NewPassField := SetupGui.Add("Edit", "w180 x90 y45 Password Center")
    
    SaveBtn := SetupGui.Add("Button", "w100 x130 y85 Default", "Save & Enable")
    SaveBtn.OnEvent("Click", HandleSetupSave)
    
    SetupGui.OnEvent("Close", (*) => ExitApp()) ; Close app if setup is canceled
    SetupGui.Show("w360 h130")
    NewPassField.Focus()
}

HandleSetupSave(*) {
    global SetupGui, NewPassField, SavedPasswordHash
    if (NewPassField.Value == "") {
        MsgBox("Password cannot be blank!", "Setup Error", "Iconx")
        return
    }
    
    ; Generate SHA256 hash of the password
    HashedValue := HashSHA256(NewPassField.Value)
    
    try {
        ; Create registry path and keys safely
        RegWrite("0", "REG_SZ", "HKEY_CURRENT_USER\Software\SettingsBlock", "FailCount")
        RegWrite("0", "REG_SZ", "HKEY_CURRENT_USER\Software\SettingsBlock", "LockoutEnd")
        RegWrite(HashedValue, "REG_SZ", "HKEY_CURRENT_USER\Software\SettingsBlock", "PasswordHash")
        
        SavedPasswordHash := HashedValue
        SetupGui.Destroy()
        MsgBox("Setup complete! Protection is now active.", "Success", "Iconi")
        StartProtectionTimer()
    } catch {
        MsgBox("Error writing to registry. Run as Administrator if needed.", "Registry Error", "Iconx")
        ExitApp()
    }
}

StartProtectionTimer() {
    SetTimer(CheckForSettings, 100)
    CheckForSettings()
}

; =========================================================================
; PROTECTION LAYER (Settings & Control Panel Block)
; =========================================================================
CheckForSettings() {
    global BlockGui
    
    SettingsOpen := WinExist("Settings ahk_class ApplicationFrameWindow")
    ControlPanelOpen := WinExist("Control Panel ahk_class CabinetWClass")
    
    if (IsBlocked && (SettingsOpen || ControlPanelOpen)) {
        if (SettingsOpen)
            WinClose("Settings ahk_class ApplicationFrameWindow")
        if (ControlPanelOpen)
            WinClose("Control Panel ahk_class CabinetWClass")
            
        try {
            if (!BlockGui.Visible) {
                CreatePhase1Window()
            }
        } catch {
            CreatePhase1Window()
        }
    }
}

CreatePhase1Window() {
    global BlockGui
    BlockGui := Gui("+AlwaysOnTop -MaximizeBox -MinimizeBox", "Access Denied")
    BlockGui.SetFont("s10", "Segoe UI")
    BlockGui.Add("Text", "w340 Center y20", "Settings is turned off.")
    UnlockBtn := BlockGui.Add("Button", "w90 x80 y55 Default", "Unlock")
    UnlockBtn.OnEvent("Click", (*) => EvaluateNavigation())
    CancelBtn := BlockGui.Add("Button", "w90 x170 y55", "Cancel")
    CancelBtn.OnEvent("Click", (*) => BlockGui.Destroy())
    BlockGui.OnEvent("Close", (*) => BlockGui.Destroy())
    BlockGui.Show("w360 h100")
}

EvaluateNavigation() {
    try {
        LockoutEndStr := RegRead("HKEY_CURRENT_USER\Software\SettingsBlock", "LockoutEnd")
    } catch {
        LockoutEndStr := "0"
    }
    if (LockoutEndStr == "0") {
        CreatePasswordWindow()
        return
    }
    TimeDifference := EnvDiff(LockoutEndStr, A_NowUTC, "Seconds")
    if (TimeDifference > 0) {
        if (TimeDifference > 3600) {
            CreateHardLockWindow()
        } else {
            CreatePasswordWindow()
            ApplyLockoutState(TimeDifference)
        }
    } else {
        CreatePasswordWindow()
    }
}

CreatePasswordWindow() {
    global BlockGui, PassField, StatusText, SubmitBtn
    if (BlockGui) {
        BlockGui.Destroy()
    }
    BlockGui := Gui("+AlwaysOnTop -MaximizeBox -MinimizeBox", "Enter Password")
    BlockGui.SetFont("s10", "Segoe UI")
    StatusText := BlockGui.Add("Text", "w340 Center y20", "Enter Password to Unlock:")
    PassField := BlockGui.Add("Edit", "w160 x100 y50 Password Center")
    SubmitBtn := BlockGui.Add("Button", "w90 x80 y95 Default", "Unlock")
    SubmitBtn.OnEvent("Click", VerifyPassword)
    CancelBtn := BlockGui.Add("Button", "w90 x170 y95", "Cancel")
    CancelBtn.OnEvent("Click", ExitPasswordWindow)
    BlockGui.OnEvent("Close", ExitPasswordWindow)
    BlockGui.Show("w360 h145")
    PassField.Focus()
}

ExitPasswordWindow(*) {
    global BlockGui
    SetTimer(UpdateCountdown, 0)
    if (BlockGui) {
        BlockGui.Destroy()
    }
}

ApplyLockoutState(SecondsLeft) {
    global PassField, SubmitBtn, StatusText
    PassField.Opt("+Disabled")
    SubmitBtn.Opt("+Disabled")
    PassField.Value := ""
    StatusText.SetFont("cRed Bold", "Segoe UI")
    StatusText.Text := "Too many failed attempts. Try again in " SecondsLeft "s."
    SetTimer(UpdateCountdown, 1000)
}

UpdateCountdown() {
    global StatusText, PassField, SubmitBtn
    try {
        LockoutEndStr := RegRead("HKEY_CURRENT_USER\Software\SettingsBlock", "LockoutEnd")
    } catch {
        LockoutEndStr := "0"
    }
    if (LockoutEndStr == "0") {
        SetTimer(UpdateCountdown, 0)
        ResetPasswordFields()
        return
    }
    TimeDifference := EnvDiff(LockoutEndStr, A_NowUTC, "Seconds")
    if (TimeDifference <= 0) {
        SetTimer(UpdateCountdown, 0)
        ResetPasswordFields()
    } else if (TimeDifference > 3600) {
        SetTimer(UpdateCountdown, 0)
        CreateHardLockWindow()
    } else {
        StatusText.Text := "Too many failed attempts. Try again in " TimeDifference "s."
    }
}

ResetPasswordFields() {
    global StatusText, PassField, SubmitBtn, BlockGui
    if (!BlockGui || !WinExist("ahk_id " BlockGui.Hwnd)) {
        return
    }
    PassField.Opt("-Disabled")
    SubmitBtn.Opt("-Disabled")
    StatusText.SetFont("Norm cDefault", "Segoe UI")
    StatusText.Text := "Enter Password to Unlock:"
    PassField.Focus()
}

CreateHardLockWindow() {
    global BlockGui
    if (BlockGui) {
        BlockGui.Destroy()
    }
    BlockGui := Gui("+AlwaysOnTop -MaximizeBox -MinimizeBox", "System Lockout")
    BlockGui.SetFont("s11 Bold", "Segoe UI")
    BlockGui.SetFont("cRed")
    BlockGui.Add("Text", "w340 Center y25", "Maximum security timeout exceeded.")
    BlockGui.SetFont("Norm s10 cDefault")
    BlockGui.Add("Text", "w340 Center y60", "Please restart your PC to attempt unlocking.")
    CloseBtn := BlockGui.Add("Button", "w100 x130 y105 Default", "OK")
    CloseBtn.OnEvent("Click", (*) => BlockGui.Destroy())
    BlockGui.OnEvent("Close", (*) => BlockGui.Destroy())
    BlockGui.Show("w360 h155")
}

CreateReenableTrackerWindow() {
    global BlockGui, ReenableSeconds, ReenableTimeLeft, IsTrackerVisible
    if (BlockGui) {
        BlockGui.Destroy()
    }
    SetTimer(CheckForSettings, 0)
    ReenableTimeLeft := ReenableSeconds
    BlockGui := Gui("+AlwaysOnTop -MaximizeBox -MinimizeBox", "Unlocked Status")
    BlockGui.SetFont("s10", "Segoe UI")
    BlockGui.Add("Text", "w340 Center y20", "Settings is currently unlocked.")
    BlockGui.SetFont("s11 Bold cGreen")
    global AutoLockText := BlockGui.Add("Text", "w340 Center y45", "Auto-locking in " ReenableTimeLeft "s")
    BlockGui.SetFont("Norm s10 cDefault")
    LockNowBtn := BlockGui.Add("Button", "w140 x110 y85 Default", "Lock Settings Now")
    LockNowBtn.OnEvent("Click", ForceRelock)
    BlockGui.OnEvent("Close", (*) => HideTrackerWindow())
    IsTrackerVisible := false
    BlockGui.Hide()
    SetTimer(UpdateReenableCountdown, 1000)
}

UpdateReenableCountdown() {
    global ReenableTimeLeft, AutoLockText, IsBlocked, BlockGui
    ReenableTimeLeft--
    if (ReenableTimeLeft <= 0) {
        SetTimer(UpdateReenableCountdown, 0)
        IsBlocked := true
        StartProtectionTimer()
        if (BlockGui) {
            BlockGui.Destroy()
        }
        MsgBox("Time expired. Settings has been re-locked.", "Locked", "Iconx T2")
    } else {
        if (IsTrackerVisible) {
            AutoLockText.Text := "Auto-locking in " ReenableTimeLeft "s"
        }
    }
}

HideTrackerWindow() {
    global BlockGui, IsTrackerVisible
    IsTrackerVisible := false
    if (BlockGui) {
        BlockGui.Hide()
    }
}

ForceRelock(*) {
    global IsBlocked, BlockGui
    SetTimer(UpdateReenableCountdown, 0)
    IsBlocked := true
    StartProtectionTimer()
    if (BlockGui) {
        BlockGui.Destroy()
    }
    MsgBox("Settings blocking has been manually re-enabled.", "Locked", "Iconi T2")
}

VerifyPassword(*) {
    global IsBlocked, BlockGui, PassField, SavedPasswordHash
    if (HashSHA256(PassField.Value) == SavedPasswordHash) {
        RegWrite("0", "REG_SZ", "HKEY_CURRENT_USER\Software\SettingsBlock", "FailCount")
        RegWrite("0", "REG_SZ", "HKEY_CURRENT_USER\Software\SettingsBlock", "LockoutEnd")
        IsBlocked := false
        CreateReenableTrackerWindow()
    } else {
        try {
            CurrentFails := Integer(RegRead("HKEY_CURRENT_USER\Software\SettingsBlock", "FailCount")) + 1
        } catch {
CurrentFails := 1
}
RegWrite(String(CurrentFails), "REG_SZ", "HKEY_CURRENT_USER\Software\SettingsBlock", "FailCount")
if (CurrentFails >= 3) {
TimeoutSeconds := 5 * (2 ** (CurrentFails - 3))
LockoutTime := A_NowUTC
LockoutTime := DateAdd(LockoutTime, TimeoutSeconds, "Seconds")
RegWrite(LockoutTime, "REG_SZ", "HKEY_CURRENT_USER\Software\SettingsBlock", "LockoutEnd")
if (TimeoutSeconds > 3600) {
CreateHardLockWindow()
} else {
ApplyLockoutState(TimeoutSeconds)
}
} else {
global StatusText
StatusText.SetFont("cRed Bold", "Segoe UI")
StatusText.Text := "Incorrect password. Access denied."
PassField.Value := ""
PassField.Focus()
}
}
}
HashSHA256(String) {
static BCRYPT_SHA256_ALGORITHM := "SHA256"
if !DllCall("bcrypt\BCryptOpenAlgorithmProvider", "Ptr*", &hAlg:=0, "Str", BCRYPT_SHA256_ALGORITHM, "Ptr", 0, "UInt", 0) == 0
return ""
buf := Buffer(StrPut(String, "UTF-8") - 1)
StrPut(String, buf, "UTF-8")
if !DllCall("bcrypt\BCryptCreateHash", "Ptr", hAlg, "Ptr*", &hHash:=0, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt", 0, "UInt", 0) == 0 {
DllCall("bcrypt\BCryptCloseAlgorithmProvider", "Ptr", hAlg, "UInt", 0)
return ""
}
DllCall("bcrypt\BCryptHashData", "Ptr", hHash, "Ptr", buf.Ptr, "UInt", buf.Size, "UInt", 0)
DllCall("bcrypt\BCryptGetProperty", "Ptr", hHash, "Str", "HashDigestLength", "UInt*", &cbHashObject:=0, "UInt", 4, "UInt*", &cbResult:=0, "UInt", 0)
pbHashObject := Buffer(cbHashObject)
DllCall("bcrypt\BCryptGetProperty", "Ptr", hHash, "Str", "HashDigestLength", "Ptr", pbHashObject.Ptr, "UInt", pbHashObject.Size, "UInt*", &cbResult, "UInt", 0)
hashBuf := Buffer(NumGet(pbHashObject, "UInt"))
DllCall("bcrypt\BCryptFinishHash", "Ptr", hHash, "Ptr", hashBuf.Ptr, "UInt", hashBuf.Size, "UInt", 0)
DllCall("bcrypt\BCryptDestroyHash", "Ptr", hHash)
DllCall("bcrypt\BCryptCloseAlgorithmProvider", "Ptr", hAlg, "UInt", 0)
Loop hashBuf.Size
out .= Format("{:02x}", NumGet(hashBuf, A_Index - 1, "UChar"))
return out
}
EnvDiff(time1, time2, units) {
return DateDiff(time1, time2, units)
}
^l:: {
ForceRelock()
}
^h:: {
global BlockGui, IsTrackerVisible, IsBlocked, ReenableTimeLeft, AutoLockText
if (!IsBlocked && BlockGui) {
if (IsTrackerVisible) {
HideTrackerWindow()
} else {
IsTrackerVisible := true
AutoLockText.Text := "Auto-locking in " ReenableTimeLeft "s"
BlockGui.Show("w360 h135")
}
}
}
; =========================================================================
; PASSWORD EXIT HOTKEY (Ctrl + Shift + Alt + E)
; =========================================================================
^+!e:: {
global ExitPrompt := Gui("+AlwaysOnTop -MinimizeBox -MaximizeBox", "Exit Verification")
ExitPrompt.SetFont("s10", "Segoe UI")
ExitPrompt.Add("Text", "w260 Center y10", "Enter password to disable script:")
global ExitPassField := ExitPrompt.Add("Edit", "w160 x60 y35 Password Center")
ConfirmBtn := ExitPrompt.Add("Button", "w80 x50 y70 Default", "Confirm")
ConfirmBtn.OnEvent("Click", HandleExitVerification)
CancelBtn := ExitPrompt.Add("Button", "w80 x140 y70", "Cancel")
CancelBtn.OnEvent("Click", (*) => ExitPrompt.Destroy())
ExitPrompt.Show("w280 h110")
}
HandleExitVerification(CtrlObj, *) {
global ExitPassField, SavedPasswordHash
if (HashSHA256(ExitPassField.Value) == SavedPasswordHash) {
CtrlObj.Gui.Destroy()
MsgBox("Script disabled successfully.", "Terminated", "Iconi T2")
ExitApp()
} else {
MsgBox("Incorrect password. Script remains active.", "Access Denied", "Iconx")
CtrlObj.Gui.Destroy()
}
}