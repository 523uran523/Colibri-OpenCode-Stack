@echo off
setlocal
title Colibri Q8 and OpenCode

set "COLIBRI_STACK_DIR=%USERPROFILE%\Colibri-OpenCode-Stack"
if not exist "%COLIBRI_STACK_DIR%\Start-EXPONENTA-Q8.ps1" (
    echo Colibri launcher not found in "%COLIBRI_STACK_DIR%".
    pause
    exit /b 1
)

cd /d "%COLIBRI_STACK_DIR%" || exit /b 1
powershell.exe -NoProfile -File "%COLIBRI_STACK_DIR%\Start-EXPONENTA-Q8.ps1"
if errorlevel 1 (
    echo Colibri or the proxy failed to start. Check "%COLIBRI_STACK_DIR%\logs".
    pause
    exit /b 1
)

call opencode
if errorlevel 1 (
    echo OpenCode failed to start.
    pause
    exit /b 1
)
