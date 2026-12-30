<#
.SYNOPSIS
    キッティング用: ローカルの使用者ユーザー(標準ユーザー)を対話式で作成する。

.DESCRIPTION
    ユーザー名・フルネーム・パスワードを順番に聞き、内容を見せて Y を押したときだけ作成する。
    パスワードは2回入力し、一致しなければ聞き直す。無期限にする。
    作った使用者は、200(scan フォルダー)が自動で選べるように覚えておく。
    ユーザー名を聞かれたときに Enter だけなら、作らずにとばす。

.EXAMPLE
    .\101-New-MainUser.ps1

.NOTES
    管理者として開いたPowerShellで実行すること。
    管理者ユーザーは 100-New-AdminUser.ps1 で別に作る。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    exit $EXIT_NG
}

Write-Host '=== 使用者ユーザーの作成(標準ユーザー、パスワード無期限) ===' -ForegroundColor Cyan

# 1. 入力
$name = Read-UserName '使用者'
if (-not $name) {
    Write-Host '[SKIP] 使用者ユーザーは作成しませんでした' -ForegroundColor Yellow
    exit $EXIT_SKIP
}
$full = Read-Host '使用者 のフルネーム(Enterで省略)'
$pw = Read-Password $name

# 2. 確認して作成
$code = Invoke-KittingUserCreation @{ Label = '使用者'; Name = $name; FullName = $full; Password = $pw; GroupSid = $SID_USERS }

# 3. 200(scan フォルダー)が、この人を自動で選べるように覚えておく
if ($code -eq $EXIT_OK) {
    try { Save-KittingMainUser $name }
    catch { Write-Host "[注意] 使用者を記録できませんでした。200 では一覧から選んでください: $($_.Exception.Message)" -ForegroundColor Yellow }
}
exit $code
