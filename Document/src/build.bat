@echo off
rem Build the HTML files from src.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1"
pause
