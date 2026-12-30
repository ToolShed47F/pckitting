<#
.SYNOPSIS
    キッティング用: ESET Endpoint Security を、画面を出さずに(サイレントで)インストールする。134(手作業)の自動版。

.DESCRIPTION
    msiexec /i <msi> /qn /norestart で、日本語で入れる(4分ほどかかる)。/qn で流した時点で、使用許諾に同意した扱いになる。
    入れるだけで、アクティベーションはしない(製品認証キーは、あとで担当者が ESET の画面から入れる)。
    LiveGrid(検出した情報を ESET に送る機能)を有効にするか無効にするかは、下の $LIVEGRID で決める。
    もう入っていれば何もしない。msiexec の詳しいログは log フォルダーに残す。

.NOTES
    管理者として開いたPowerShellで実行すること。
    版が変わったら、下の $MSI を直す。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

# ESET LiveGrid のフィードバック(手作業のインストールで、使用許諾の次に選ぶもの)。値を変えるだけでよい
#   '1' … 有効(評価システム、フィードバック、匿名の統計を全部使う)
#   '0' … 無効(評価システムだけ使い、フィードバックと統計は送らない)
#   ''  … 指定しない(ESET の初期値のまま)
[string]$LIVEGRID = ''

$ROOT     = Split-Path $PSScriptRoot
$MSI      = Join-Path $ROOT 'installers\ESET Endpoint Security\Ver.13.1.2047.0\ees_nt64_full_JPN.msi'
$APP_NAME = 'ESET Endpoint Security'   # 「インストールされているアプリ」に出る名前
$LOG_DIR  = Join-Path $ROOT 'log'
$WAIT_MIN = 30                         # この分数を過ぎても終わらなければ、止まっているとみなす

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    exit $EXIT_NG
}

Write-Host '=== ESET のインストール ===' -ForegroundColor Cyan

if ($LIVEGRID -notin '', '0', '1') {
    Write-Host "[NG] `$LIVEGRID は '1'、'0'、'' のどれかにしてください(今の値: $LIVEGRID)" -ForegroundColor Red
    exit $EXIT_NG
}

# 1. もう入っていれば何もしない
$before = @(Get-InstalledApp $APP_NAME)
if ($before.Count -gt 0) {
    Write-Host "[OK] 「$APP_NAME」はもう入っています" -ForegroundColor Green
    Show-InstalledApp $before
    exit $EXIT_OK
}

# 2. インストーラーを確かめる
if (-not (Test-Path -LiteralPath $MSI)) {
    Write-Host "[NG] インストーラーが見つかりません: $MSI" -ForegroundColor Red
    exit $EXIT_NG
}
if (-not (Test-InstallerSignature $MSI)) { exit $EXIT_NG }

# 3. 入れる(書けない場所をログに渡すと msiexec が失敗するので、書けるか先に確かめる)
$msiArgs = "/i `"$MSI`" /qn /norestart PRODUCT_LANG=1041 PRODUCT_LANG_CODE=ja-jp"   # 1041 = 日本語
if ($LIVEGRID) { $msiArgs += " CFG_LIVEGRID_ENABLED=$LIVEGRID" }
$log = Join-Path $LOG_DIR ('ESET_{0}_{1:yyyyMMdd_HHmmss}.log' -f $env:COMPUTERNAME, (Get-Date))
try {
    [void][IO.Directory]::CreateDirectory($LOG_DIR)
    [IO.File]::WriteAllText($log, '')
    $msiArgs += " /L*v `"$log`""
} catch { $log = 'なし(書けないため)' }

Write-Host "  LiveGrid: $(switch ($LIVEGRID) { '1' { '有効' } '0' { '無効' } default { '指定なし(ESET の初期値)' } })"
Write-Host "`n画面を出さずにインストールしています。4分ほどかかるので、そのままお待ちください..."
$sw = [Diagnostics.Stopwatch]::StartNew()
try {
    $p = Start-Process msiexec.exe -ArgumentList $msiArgs -PassThru -ErrorAction Stop
} catch {
    Write-Host "[NG] msiexec を実行できませんでした: $($_.Exception.Message)" -ForegroundColor Red
    exit $EXIT_NG
}
$null = $p.Handle   # これを読んでおかないと、終わったあとに終了コードを取れないことがある
while (-not $p.WaitForExit(30000)) {
    Write-Host ('  実行中... {0}分{1:00}秒' -f [int][Math]::Floor($sw.Elapsed.TotalMinutes), $sw.Elapsed.Seconds) -ForegroundColor DarkGray
    if ($sw.Elapsed.TotalMinutes -ge $WAIT_MIN) {
        Write-Host "[NG] $WAIT_MIN 分たっても終わりません。ログ: $log" -ForegroundColor Red
        exit $EXIT_NG
    }
}
$rc = $p.ExitCode

# 4. 入ったか確かめる
$after = @(Get-InstalledApp $APP_NAME)
if ($rc -notin 0, 3010, 1641 -or $after.Count -eq 0) {
    Write-Host "[NG] ESET を入れられませんでした(msiexec の終了コード: $rc)" -ForegroundColor Red
    if ($rc -eq 1618) { Write-Host '     ほかのインストールが動いています。終わってから、もう一度流してください。' -ForegroundColor Red }
    Write-Host "     ログ: $log" -ForegroundColor Red
    exit $EXIT_NG
}
Write-Host '[OK] ESET を入れました' -ForegroundColor Green
Show-InstalledApp $after
if ($rc -ne 0) { exit $EXIT_RESTART }
exit $EXIT_OK
