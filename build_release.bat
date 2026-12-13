
@echo off
setlocal
title Flutter Release APK Builder

:: Set Flutter project path
set "PROJECT=E:\Neel\Project\masterdocumentreader"

:: Navigate to project directory
cd /d "%PROJECT%"

if errorlevel 1 (
    echo ERROR: Project directory not found!
    pause
    exit /b 1
)

:: Sound configuration
set "SOUND=%PROJECT%\sound"
set "PLAYER=%PROJECT%\play_sound.ps1"

echo ========================================
echo       FLUTTER RELEASE APK BUILDER
echo ========================================
echo.
echo Project: %PROJECT%
echo.

echo [1/2] Getting Flutter dependencies...
call flutter pub get

if errorlevel 1 goto prerequisite_error

echo SUCCESS: Dependencies installed!

echo.
echo [2/2] Building Release APK...
call flutter build apk --release

if errorlevel 1 goto build_failed

echo.
echo ========================================
echo       BUILD COMPLETED SUCCESSFULLY!
echo ========================================

call :playSound success.mp3

echo.
echo APK Location:
echo %PROJECT%\build\app\outputs\flutter-apk\app-release.apk

pause
exit /b 0

:build_failed
echo.
echo ========================================
echo       APK BUILD FAILED!
echo ========================================

call :playSound fail.mp3

pause
exit /b 1

:prerequisite_error
echo.
echo ERROR: Dependency resolution failed.
echo APK build was not started.
pause
exit /b 1

:playSound
powershell -NoProfile -ExecutionPolicy Bypass -File "%PLAYER%" "%SOUND%\%~1"

if errorlevel 1 echo WARNING: Unable to play sound.

exit /b 0
