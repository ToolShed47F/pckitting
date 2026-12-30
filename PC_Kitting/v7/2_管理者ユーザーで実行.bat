@echo off
rem Kitting phase 1, steps 101 and later (sign in as the new administrator). Double-click to run. Opens PowerShell as administrator (UAC prompt).
set "KIT=%~dp0scripts\Run-Kitting.ps1"
if not exist "%KIT%" goto NOTFOUND
powershell -NoProfile -Command "$q = [string][char]34; try { Start-Process powershell.exe -Verb RunAs -ErrorAction Stop -ArgumentList ('-NoExit -NoProfile -ExecutionPolicy Bypass -File ' + $q + $env:KIT + $q + ' -Phase 1 -From 101') } catch { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }"
if errorlevel 1 pause
exit /b

:NOTFOUND
echo [NG] Not found: "%KIT%"
pause
exit /b 1
