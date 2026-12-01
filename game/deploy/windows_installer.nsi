Unicode true
RequestExecutionLevel user

!include "MUI2.nsh"

!ifndef PRODUCT_NAME
  !define PRODUCT_NAME "糰糰島"
!endif
!ifndef PRODUCT_ID
  !define PRODUCT_ID "TuanIsland"
!endif
!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${PRODUCT_ID}"

Name "${PRODUCT_NAME}"
OutFile "${OUTPUT_FILE}"
InstallDir "$LOCALAPPDATA\${PRODUCT_ID}"
InstallDirRegKey HKCU "${UNINSTALL_KEY}" "InstallLocation"

!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "TradChinese"

Function .onInit
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File /oname=windows_setup_update.ps1 "${__FILEDIR__}\windows_setup_update.ps1"
  File /oname=update-release-public.pem "${__FILEDIR__}\..\update-release-public.pem"
  StrCpy $1 ""
  IfSilent 0 +2
  StrCpy $1 "-SkipOnline"
  Call CheckSetupVersion
FunctionEnd

Function CheckSetupVersion
  ClearErrors
  ExecWait '"$SYSDIR\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "$PLUGINSDIR\windows_setup_update.ps1" -CurrentVersion "${APP_VERSION}" -PublicKey "$PLUGINSDIR\update-release-public.pem" -ProductId "${PRODUCT_ID}" $1' $0
  IfErrors unable_to_check
  StrCmp $0 "0" done
  StrCmp $0 "42" handoff
  StrCmp $0 "43" older
unable_to_check:
  ReadRegStr $0 HKCU "${UNINSTALL_KEY}" "InstallLocation"
  StrCmp $0 "" done
  IfFileExists "$0\TuanIsland.exe" 0 done
  MessageBox MB_OK|MB_ICONEXCLAMATION "無法確認電腦上已安裝的版本。請稍後重新開啟安裝檔。" /SD IDOK
  SetErrorLevel 1
  Quit
older:
  MessageBox MB_OK|MB_ICONINFORMATION "這台電腦已安裝較新的糰糰島。已保留目前安裝的版本。" /SD IDOK
  SetErrorLevel 43
  Quit
handoff:
  SetErrorLevel 0
  Quit
done:
FunctionEnd

Section "Game"
  System::Call 'kernel32::CreateMutexW(p 0, i 0, w "Local\${PRODUCT_ID}-SetupWrite") p .r2 ?e'
  Pop $3
  StrCmp $2 "0" busy
  StrCmp $3 "183" busy
  StrCpy $1 "-SkipOnline"
  Call CheckSetupVersion
  SetShellVarContext current
  SetOutPath "$INSTDIR"
  ClearErrors
  File "${INPUT_DIR}\TuanIsland.exe"
  File "${INPUT_DIR}\island_world_lock.dll"
  File /oname=Godot-LICENSE.txt "${ENGINE_DIR}\LICENSE.txt"
  File /oname=Godot-COPYRIGHT.txt "${ENGINE_DIR}\COPYRIGHT.txt"
  File /oname=NotoSansTC-OFL.txt "${__FILEDIR__}\..\assets\fonts\OFL.txt"
  File /oname=Native-lock-LICENSE.txt "${__FILEDIR__}\..\native\world_lock\LICENSE.txt"
  IfErrors failed
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\${PRODUCT_NAME}.lnk" "$INSTDIR\TuanIsland.exe"
  IfErrors failed
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "${PRODUCT_NAME}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\TuanIsland.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '$\"$INSTDIR\Uninstall.exe$\"'
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1
  IfErrors failed
  Goto done
busy:
  MessageBox MB_OK|MB_ICONEXCLAMATION "另一個糰糰島安裝程式正在執行。請等它完成再試一次。" /SD IDOK
  SetErrorLevel 44
  Quit
failed:
  System::Call 'kernel32::CloseHandle(p r2)'
  Abort "無法安裝糰糰島。請關閉遊戲並確認安裝目錄可寫入。"
done:
  System::Call 'kernel32::CloseHandle(p r2)'
SectionEnd

Section "Uninstall"
  SetShellVarContext current
  ClearErrors
  Delete "$INSTDIR\TuanIsland.exe"
  Delete "$INSTDIR\island_world_lock.dll"
  IfErrors failed
  Delete "$INSTDIR\Godot-LICENSE.txt"
  Delete "$INSTDIR\Godot-COPYRIGHT.txt"
  Delete "$INSTDIR\NotoSansTC-OFL.txt"
  Delete "$INSTDIR\Native-lock-LICENSE.txt"
  Delete "$SMPROGRAMS\${PRODUCT_NAME}.lnk"
  DeleteRegKey HKCU "${UNINSTALL_KEY}"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  Goto done
failed:
  Abort "請先關閉糰糰島，再解除安裝。"
done:
SectionEnd
