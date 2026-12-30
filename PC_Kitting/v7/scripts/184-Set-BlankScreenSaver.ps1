<#
.SYNOPSIS
    キッティング用: スクリーンセーバーを「ブランク」15分、再開時にログオン画面に戻る設定にする。

.DESCRIPTION
    スクリーンセーバーはユーザーごとの設定なので、次の2か所に書き込む。
      - 今ログオンしているユーザー
      - 既定のユーザー(C:\Users\Default)… このあと初めてログオンするユーザー全員に引き継がれる

.EXAMPLE
    .\184-Set-BlankScreenSaver.ps1

.NOTES
    管理者として開いたPowerShellで実行すること。
    使用者ユーザーが初めてログオンする前に実行すること(ログオン済みのユーザーには効かない)。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$TIMEOUT_SEC = 900   # 15分
$HIVE_NAME   = 'KittingDefault'

$values = [ordered]@{
    'SCRNSAVE.EXE'        = 'C:\Windows\system32\scrnsave.scr'   # ブランク
    'ScreenSaveActive'    = '1'
    'ScreenSaveTimeOut'   = "$TIMEOUT_SEC"
    'ScreenSaverIsSecure' = '1'                                  # 再開時にログオン画面に戻る
}

function Exit-Script([int]$Code) {
    exit $Code
}

function Set-ScreenSaverValues([string]$KeyPath) {
    if (-not (Test-Path -LiteralPath $KeyPath)) { New-Item -Path $KeyPath -Force -ErrorAction Stop | Out-Null }  # 既にあるキーに -Force を付けると中身が消えるので、無いときだけ作る
    foreach ($name in $values.Keys) {
        Set-ItemProperty -Path $KeyPath -Name $name -Value $values[$name] -Type String -ErrorAction Stop
    }
}

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    Exit-Script 1
}

Write-Host '=== スクリーンセーバー(ブランク 15分・ロックあり) ===' -ForegroundColor Cyan
Write-Host "  書き込み先1: 今のユーザー($env:USERNAME)"
Write-Host '  書き込み先2: 既定のユーザー(このあと初めてログオンするユーザー全員)'

$ng = $false

# 1. 今のユーザー
try {
    Set-ScreenSaverValues 'HKCU:\Control Panel\Desktop'
    Write-Host "[OK] 今のユーザー($env:USERNAME)に設定しました" -ForegroundColor Green
} catch {
    Write-Host "[NG] 今のユーザーに設定できませんでした: $($_.Exception.Message)" -ForegroundColor Red
    $ng = $true
}

# 2. 既定のユーザー(NTUSER.DAT を一時的に読み込んで書き込む)
try {
    Invoke-DefaultUserHive {
        Set-ScreenSaverValues "Registry::HKEY_USERS\$HIVE_NAME\Control Panel\Desktop"
        Write-Host '[OK] 既定のユーザーに設定しました' -ForegroundColor Green
    }
} catch {
    Write-Host "[NG] 既定のユーザーに設定できませんでした: $($_.Exception.Message)" -ForegroundColor Red
    $ng = $true
}

# 3. 確認
Write-Host "`n--- 今のユーザーの値 ---"
Get-ItemProperty 'HKCU:\Control Panel\Desktop' | Select-Object @($values.Keys) | Format-List

if ($ng) { Exit-Script 1 }
Write-Host '反映はサインアウト/サインイン後です。' -ForegroundColor Cyan
Exit-Script 0
