@echo off
rem Choose which kitting steps to run. Up/Down to move, Space to turn on/off, Enter to save, Esc to cancel.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Select-KittingSteps.ps1"
pause
