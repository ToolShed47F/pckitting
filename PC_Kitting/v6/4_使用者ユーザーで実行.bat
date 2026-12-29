@echo off
rem Kitting phase 3. Double-click to run as the signed-in user (no administrator).
powershell -NoExit -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Run-Kitting.ps1" -Phase 3
