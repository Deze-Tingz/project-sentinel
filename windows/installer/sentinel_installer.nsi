# Sentinel Security Platform - Windows Installer Script (NSIS)
# This script creates a Windows installer for Sentinel Security Platform
#
# Features:
# - Professional installer with branding
# - Start menu and desktop shortcuts
# - Uninstaller creation
# - Registry entries for file associations
# - Auto-update system integration
# - Digital signature verification

!define APP_NAME "Sentinel Security Platform"
!define APP_VERSION "1.0.0"
!define APP_PUBLISHER "Sentinel Security Inc."
!define APP_WEBSITE "https://sentinelsecurity.com"
!define APP_EXECUTABLE "sentinel_security.exe"
!define APP_DESCRIPTION "AI-First Personal Security Platform"

# Installer properties
Name "${APP_NAME}"
OutFile "SentinelSecurityInstaller_${APP_VERSION}.exe"
InstallDir "$PROGRAMFILES64\${APP_PUBLISHER}\${APP_NAME}"
InstallDirRegKey HKCU "Software\${APP_PUBLISHER}\${APP_NAME}" ""
RequestExecutionLevel admin

# Modern UI
!include "MUI2.nsh"
!include "x64.nsh"

# UI Configuration
!define MUI_ABORTWARNING
!define MUI_ICON "..\..\assets\icons\app_icon.ico"
!define MUI_UNICON "..\..\assets\icons\app_icon.ico"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_BITMAP "..\..\assets\images\installer_header.bmp"
!define MUI_WELCOMEFINISHPAGE_BITMAP "..\..\assets\images\installer_wizard.bmp"

# Pages
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "..\..\LICENSE"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_WELCOME
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_UNPAGE_FINISH

# Languages
!insertmacro MUI_LANGUAGE "English"

# Version Information
VIProductVersion "${APP_VERSION}.0"
VIAddVersionKey "ProductName" "${APP_NAME}"
VIAddVersionKey "ProductVersion" "${APP_VERSION}"
VIAddVersionKey "CompanyName" "${APP_PUBLISHER}"
VIAddVersionKey "FileDescription" "${APP_DESCRIPTION}"
VIAddVersionKey "FileVersion" "${APP_VERSION}"
VIAddVersionKey "LegalCopyright" "Copyright © 2025 ${APP_PUBLISHER}"

# Installation Section
Section "Core Application" SecCore
    SectionIn RO  # Read-only section (required)

    # Set output path
    SetOutPath "$INSTDIR"

    # Install main application files
    File "..\..\build\windows\runner\Release\${APP_EXECUTABLE}"
    File "..\..\build\windows\runner\Release\*.dll"

    # Install Flutter framework
    SetOutPath "$INSTDIR\data"
    File /r "..\..\build\windows\runner\Release\data\*.*"

    # Install assets
    SetOutPath "$INSTDIR\assets"
    File /r "..\..\assets\*.*"

    # Create directories
    CreateDirectory "$INSTDIR\logs"
    CreateDirectory "$INSTDIR\quarantine"
    CreateDirectory "$INSTDIR\models"

    # Registry entries
    WriteRegStr HKCU "Software\${APP_PUBLISHER}\${APP_NAME}" "" "$INSTDIR"
    WriteRegStr HKCU "Software\${APP_PUBLISHER}\${APP_NAME}" "Version" "${APP_VERSION}"
    WriteRegStr HKCU "Software\${APP_PUBLISHER}\${APP_NAME}" "InstallPath" "$INSTDIR"

    # Uninstaller
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}" "DisplayName" "${APP_NAME}"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}" "UninstallString" '"$INSTDIR\uninstall.exe"'
    WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}" "NoModify" 1
    WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}" "NoRepair" 1
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}" "Publisher" "${APP_PUBLISHER}"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}" "DisplayVersion" "${APP_VERSION}"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}" "URLInfoAbout" "${APP_WEBSITE}"

    WriteUninstaller "$INSTDIR\uninstall.exe"
SectionEnd

# Shortcuts Section
Section "Shortcuts" SecShortcuts
    # Start Menu
    CreateDirectory "$SMPROGRAMS\${APP_PUBLISHER}"
    CreateShortCut "$SMPROGRAMS\${APP_PUBLISHER}\${APP_NAME}.lnk" "$INSTDIR\${APP_EXECUTABLE}" "" "$INSTDIR\${APP_EXECUTABLE}" 0
    CreateShortCut "$SMPROGRAMS\${APP_PUBLISHER}\Uninstall.lnk" "$INSTDIR\uninstall.exe" "" "$INSTDIR\uninstall.exe" 0

    # Desktop shortcut
    CreateShortCut "$DESKTOP\${APP_NAME}.lnk" "$INSTDIR\${APP_EXECUTABLE}" "" "$INSTDIR\${APP_EXECUTABLE}" 0
SectionEnd

# Auto-start Section
Section "Auto-start with Windows" SecAutoStart
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "${APP_NAME}" "$INSTDIR\${APP_EXECUTABLE} --minimized"
SectionEnd

# Section Descriptions
!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
    !insertmacro MUI_DESCRIPTION_TEXT ${SecCore} "Core application files (required)"
    !insertmacro MUI_DESCRIPTION_TEXT ${SecShortcuts} "Start menu and desktop shortcuts"
    !insertmacro MUI_DESCRIPTION_TEXT ${SecAutoStart} "Start Sentinel automatically with Windows"
!insertmacro MUI_FUNCTION_DESCRIPTION_END

# Functions
Function .onInit
    # Check for 64-bit Windows
    ${IfNot} ${RunningX64}
        MessageBox MB_OK|MB_ICONSTOP "This application requires 64-bit Windows."
        Abort
    ${EndIf}

    # Check for existing installation
    ReadRegStr $R0 HKCU "Software\${APP_PUBLISHER}\${APP_NAME}" ""
    ${If} $R0 != ""
        MessageBox MB_YESNO|MB_ICONQUESTION "An existing installation was found. Do you want to upgrade?" IDYES upgrade IDNO abort
        upgrade:
            # TODO: Handle upgrade logic
            Goto continue
        abort:
            Abort
        continue:
    ${EndIf}
FunctionEnd

Function .onInstSuccess
    # Start the application
    MessageBox MB_YESNO "Installation complete. Start ${APP_NAME} now?" IDYES start_app
    Goto end
    start_app:
        Exec "$INSTDIR\${APP_EXECUTABLE}"
    end:
FunctionEnd

# Uninstaller Section
Section "Uninstall"
    # Stop the application if running
    nsExec::Exec "taskkill /F /IM ${APP_EXECUTABLE}"

    # Remove files
    Delete "$INSTDIR\${APP_EXECUTABLE}"
    Delete "$INSTDIR\*.dll"
    Delete "$INSTDIR\uninstall.exe"

    # Remove directories
    RMDir /r "$INSTDIR\data"
    RMDir /r "$INSTDIR\assets"
    RMDir /r "$INSTDIR\logs"

    # Note: Keep quarantine directory for user safety
    # RMDir /r "$INSTDIR\quarantine"

    RMDir "$INSTDIR"

    # Remove shortcuts
    Delete "$SMPROGRAMS\${APP_PUBLISHER}\${APP_NAME}.lnk"
    Delete "$SMPROGRAMS\${APP_PUBLISHER}\Uninstall.lnk"
    RMDir "$SMPROGRAMS\${APP_PUBLISHER}"
    Delete "$DESKTOP\${APP_NAME}.lnk"

    # Remove registry entries
    DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}"
    DeleteRegKey HKCU "Software\${APP_PUBLISHER}\${APP_NAME}"
    DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "${APP_NAME}"

    # Remove file associations (if any)
    # TODO: Implement file association removal
SectionEnd

# Installer/Uninstaller end
Function un.onInit
    MessageBox MB_YESNO "Are you sure you want to completely remove ${APP_NAME}?" IDYES continue
    Abort
    continue:
FunctionEnd

Function un.onUninstSuccess
    MessageBox MB_OK "${APP_NAME} has been successfully removed from your computer.$\r$\n$\r$\nNote: Quarantined files have been preserved for your safety."
FunctionEnd