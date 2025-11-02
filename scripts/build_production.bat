@echo off
:: Sentinel Security Platform - Production Build Script
:: This script builds the complete production-ready Sentinel Security Platform
::
:: Requirements:
:: - Flutter SDK 3.13.0+
:: - Visual Studio 2019+ with C++ tools
:: - NSIS 3.0+ for installer creation
:: - Code signing certificate for release builds

setlocal enabledelayedexpansion

echo ========================================
echo   Sentinel Security Platform Builder
echo   Version 1.0.0 - Production Release
echo ========================================
echo.

:: Configuration
set APP_NAME=Sentinel Security Platform
set APP_VERSION=1.0.0
set BUILD_DIR=build\windows\runner\Release
set ASSETS_DIR=assets
set CONFIG_DIR=config
set INSTALLER_DIR=windows\installer

:: Check prerequisites
echo [1/8] Checking prerequisites...

:: Check Flutter
flutter --version >nul 2>&1
if %errorlevel% neq 0 (
    echo ERROR: Flutter SDK not found. Please install Flutter and add to PATH.
    exit /b 1
)

:: Check NSIS (for installer)
makensis /VERSION >nul 2>&1
if %errorlevel% neq 0 (
    echo WARNING: NSIS not found. Installer creation will be skipped.
    set SKIP_INSTALLER=1
)

echo ✓ Prerequisites checked

:: Clean previous builds
echo [2/8] Cleaning previous builds...
if exist build (
    rmdir /s /q build
)
if exist installer_output (
    rmdir /s /q installer_output
)
mkdir installer_output
echo ✓ Build directory cleaned

:: Get dependencies
echo [3/8] Getting Flutter dependencies...
flutter pub get
if %errorlevel% neq 0 (
    echo ERROR: Failed to get Flutter dependencies
    exit /b 1
)
echo ✓ Dependencies retrieved

:: Generate code (if needed)
echo [4/8] Generating code...
flutter packages pub run build_runner build --delete-conflicting-outputs
echo ✓ Code generation completed

:: Run tests
echo [5/8] Running tests...
flutter test
if %errorlevel% neq 0 (
    echo WARNING: Some tests failed. Continue? (Y/N)
    set /p CONTINUE=
    if /i "!CONTINUE!" neq "Y" (
        echo Build cancelled.
        exit /b 1
    )
)
echo ✓ Tests completed

:: Build Flutter application
echo [6/8] Building Flutter Windows application...
flutter build windows --release --build-name=%APP_VERSION% --build-number=1
if %errorlevel% neq 0 (
    echo ERROR: Flutter build failed
    exit /b 1
)
echo ✓ Flutter build completed

:: Copy production configuration
echo [7/8] Copying production assets...
if exist %BUILD_DIR%\data\flutter_assets\%CONFIG_DIR% (
    rmdir /s /q %BUILD_DIR%\data\flutter_assets\%CONFIG_DIR%
)
xcopy /s /i %CONFIG_DIR% %BUILD_DIR%\data\flutter_assets\%CONFIG_DIR%

:: Verify critical files exist
if not exist "%BUILD_DIR%\sentinel_security.exe" (
    echo ERROR: Main executable not found
    exit /b 1
)

echo ✓ Production assets copied

:: Create installer
if not defined SKIP_INSTALLER (
    echo [8/8] Creating Windows installer...

    :: Copy installer script
    copy %INSTALLER_DIR%\sentinel_installer.nsi installer_output\

    :: Create installer
    pushd installer_output
    makensis sentinel_installer.nsi
    if %errorlevel% neq 0 (
        echo ERROR: Installer creation failed
        popd
        exit /b 1
    )
    popd

    echo ✓ Installer created: installer_output\SentinelSecurityInstaller_%APP_VERSION%.exe
) else (
    echo [8/8] Skipping installer creation (NSIS not available)
)

:: Build summary
echo.
echo ========================================
echo           BUILD COMPLETED
echo ========================================
echo.
echo Application: %APP_NAME%
echo Version: %APP_VERSION%
echo Build Type: Release (Production)
echo.
echo Output Files:
echo   Executable: %BUILD_DIR%\sentinel_security.exe
echo   Dependencies: %BUILD_DIR%\*.dll
echo   Assets: %BUILD_DIR%\data\flutter_assets\
if not defined SKIP_INSTALLER (
    echo   Installer: installer_output\SentinelSecurityInstaller_%APP_VERSION%.exe
)
echo.

:: File sizes
for %%f in ("%BUILD_DIR%\sentinel_security.exe") do (
    echo Executable size: %%~zf bytes
)

:: Optional: Code signing
echo.
echo Next Steps:
echo 1. Test the application: %BUILD_DIR%\sentinel_security.exe
echo 2. Sign the executable with your code signing certificate
echo 3. Test the installer (if created)
echo 4. Upload to distribution channels
echo.

:: Optional: Open build directory
set /p OPEN_DIR=Open build directory? (Y/N):
if /i "%OPEN_DIR%"=="Y" (
    explorer %BUILD_DIR%
)

echo Build script completed successfully!
pause