; Visor writes its sign-in start entry, its visor:// link and the visor command itself
; (src/prefs.rs, src/dev.rs), so the uninstaller has to take them away, or Windows keeps
; trying to start a program that's gone.
!macro NSIS_HOOK_POSTUNINSTALL
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Visor"
  DeleteRegKey HKCU "Software\Classes\visor"
  Delete "$LOCALAPPDATA\Microsoft\WindowsApps\visor.cmd"
!macroend
