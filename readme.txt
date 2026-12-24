Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

iwr https://github.com/ToolShed47F/pckitting/archive/refs/heads/main.zip -OutFile "$env:USERPROFILE\Downloads\pckitting.zip" -UseBasicParsing
Expand-Archive "$env:USERPROFILE\Downloads\pckitting.zip" -DestinationPath "$env:USERPROFILE\Downloads\pckitting" -Force
Get-ChildItem "$env:USERPROFILE\Downloads\pckitting" -Recurse -File | Unblock-File
Remove-Item "$env:USERPROFILE\Downloads\pckitting.zip"

Clear-History
[Microsoft.PowerShell.PSConsoleReadLine]::ClearHistory()
Remove-Item (Get-PSReadLineOption).HistorySavePath -ErrorAction SilentlyContinue
