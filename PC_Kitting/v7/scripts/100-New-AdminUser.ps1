<#
.SYNOPSIS
    キッティング用: ローカルの管理者ユーザーを対話式で作成し、サインアウトする。

.DESCRIPTION
    ユーザー名・フルネーム・パスワードを順番に聞き、内容を見せて Y を押したときだけ作成する。
    パスワードは2回入力し、一致しなければ聞き直す。空にはできない。無期限にする。
    作成できたら、サインアウトするかを聞く。
        Enter … サインアウトする。作った管理者でログオンし、「2_管理者ユーザーで実行.bat」で続きを進める
        N     … サインアウトしない
    ユーザー名を聞かれたときに Enter だけなら、作らずにとばす(サインアウトもしない)。
    config\AdminUser.txt に名前を書いておくと、Enter だけでその名前になる。このときは N でとばす。

.EXAMPLE
    .\100-New-AdminUser.ps1

.NOTES
    管理者として開いたPowerShellで実行すること。
    使用者ユーザーは 101-New-MainUser.ps1、作業用ユーザーの削除は 210-Remove-SetupUser.ps1 で別に行う。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    exit $EXIT_NG
}

Write-Host '=== 管理者ユーザーの作成(Administrators、パスワード無期限) ===' -ForegroundColor Cyan

# 1. 入力
$ADMIN_FILE = Join-Path (Split-Path $PSScriptRoot) 'config\AdminUser.txt'   # 無くてもよい
$default = Get-Content -LiteralPath $ADMIN_FILE -Encoding UTF8 -ErrorAction SilentlyContinue |
    ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') } | Select-Object -First 1
$name = Read-UserName '管理者' $default
if (-not $name) {
    Write-Host '[SKIP] 管理者ユーザーは作成しませんでした' -ForegroundColor Yellow
    exit $EXIT_SKIP
}
$full = Read-Host '管理者 のフルネーム(Enterで「管理者」)'
if (-not $full) { $full = '管理者' }
$pw = Read-Password $name -Required

# 2. 確認して作成
$code = Invoke-KittingUserCreation @{ Label = '管理者'; Name = $name; FullName = $full; Password = $pw; GroupSid = $SID_ADMINISTRATORS }
if ($code -ne $EXIT_OK) { exit $code }

# 3. サインアウト
Write-Host '--- サインアウト ---' -ForegroundColor Cyan
Write-Host "  サインアウトしたら、$name でログオンして「2_管理者ユーザーで実行.bat」を流してください。"
Write-Host '  開いているほかのアプリは、先に保存して閉じてください。' -ForegroundColor Yellow
do {   # 打ち間違いでサインアウトしないように、Enter だけか N 以外は聞き直す
    $a = (Read-Host 'Enter でサインアウト(やめるときは N を入れて Enter)').Trim()
} until ($a -match '^[nNｎＮ]?$')
if ($a) {
    Write-Host 'サインアウトをやめました。' -ForegroundColor Yellow
    exit $EXIT_OK
}

# Run-Kitting.ps1 から流しているときは、結果とログを残してから、親がサインアウトする
if ($KITTING_RUNNER) { exit $EXIT_SIGNOUT }
if (-not (Invoke-KittingSignOut)) { exit $EXIT_NG }
exit $EXIT_OK
