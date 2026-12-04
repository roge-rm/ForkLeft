; The Windows installer, built on Linux with NSIS (makensis) by tools/package-desktop.sh. It
; installs for the current user only, with no administrator prompt, into
; %LOCALAPPDATA%\Programs\ForkLeft, with a Start menu entry and an uninstall entry in
; Settings > Apps. Saves live in %APPDATA%\Godot\app_userdata\ForkLeft and are left alone.
;
;   makensis -DVERSION=0.9.0 -DEXE=<ForkLeft.exe> -DLICENSE=<LICENSE> -DICON=<icon.ico> -DOUT=<setup.exe> installer.nsi

Unicode true
SetCompressor /SOLID lzma

!ifndef VERSION | EXE | LICENSE | ICON | OUT
  !error "VERSION, EXE, LICENSE, ICON and OUT are given by the build"
!endif

!define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\ForkLeft"

Name "ForkLeft"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\ForkLeft"
InstallDirRegKey HKCU "${KEY}" "InstallLocation"
RequestExecutionLevel user

VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "ForkLeft"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "FileDescription" "ForkLeft setup"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "Copyright (C) 2026 Dan Hunke. GPLv3 or later."

!include "MUI2.nsh"
!include "x64.nsh"
!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_FINISHPAGE_RUN "$INSTDIR\ForkLeft.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Start ForkLeft"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "ForkLeft needs 64-bit Windows."
    Abort
  ${EndIf}
FunctionEnd

Section
  SetOutPath "$INSTDIR"
  File "/oname=ForkLeft.exe" "${EXE}"
  File "/oname=LICENSE.txt" "${LICENSE}"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\ForkLeft.lnk" "$INSTDIR\ForkLeft.exe"

  WriteRegStr HKCU "${KEY}" "DisplayName" "ForkLeft"
  WriteRegStr HKCU "${KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${KEY}" "Publisher" "Dan Hunke"
  WriteRegStr HKCU "${KEY}" "DisplayIcon" "$INSTDIR\ForkLeft.exe"
  WriteRegStr HKCU "${KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${KEY}" "URLInfoAbout" "https://github.com/roge-rm/ForkLeft"
  SectionGetSize 0 $0
  WriteRegDWORD HKCU "${KEY}" "EstimatedSize" $0
  WriteRegDWORD HKCU "${KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${KEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  Delete "$SMPROGRAMS\ForkLeft.lnk"
  Delete "$INSTDIR\ForkLeft.exe"
  Delete "$INSTDIR\LICENSE.txt"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${KEY}"
SectionEnd
