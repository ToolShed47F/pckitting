<#
.SYNOPSIS
    検証用: コワークストレージドライブの .msi を、画面を出さずに(サイレントで)インストールできるか試す。

.DESCRIPTION
    msiexec /i <msi> /qn /norestart で入れて、次の2つで判定する。
      - msiexec の終了コード
      - 「インストールされているアプリ」に、この .msi の製品コードで登録されたか
    msiexec の詳しいログを log フォルダーに残す。
    もう入っているPCでは試せないので、先に -Uninstall で消してから流す。
    Run-Kitting.ps1 からは流れない(ファイル名が番号で始まらないため)。

.EXAMPLE
    .\Coworktest.ps1              # サイレントインストールを試す
    .\Coworktest.ps1 -Uninstall   # サイレントで消す(もう一度試すとき)

.NOTES
    管理者でなければ、UAC を出して管理者で開き直す。
#>
param([switch]$Uninstall)

. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$ROOT     = Split-Path $PSScriptRoot
$MSI      = Join-Path $ROOT 'installers\CoworkStorage\コワークストレージドライブ 1.0.22677 (x64-ja).msi'
$LOG_DIR  = Join-Path $ROOT 'log'
$WAIT_MIN = 15   # この分数を過ぎても終わらなければ、止まっているとみなす

if (-not (Test-KittingAdmin)) {
    Write-Host '管理者で開き直します(UAC で「はい」を押してください)。'
    $a = "-NoExit -NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($Uninstall) { $a += ' -Uninstall' }
    try { Start-Process powershell.exe -Verb RunAs -ArgumentList $a -ErrorAction Stop; exit $EXIT_OK }
    catch { Write-Host "[NG] 管理者で開けませんでした: $($_.Exception.Message)" -ForegroundColor Red; exit $EXIT_NG }
}

# .msi の中から、製品名・バージョン・製品コードなどを読む
function Get-MsiProperty([string]$Path) {
    $result = @{}
    $installer = New-Object -ComObject WindowsInstaller.Installer
    $db = $null; $view = $null
    try {
        $db   = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($Path, 0))
        $view = $db.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $db, @('SELECT `Property`, `Value` FROM `Property`'))
        [void]$view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)
        while ($rec = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)) {
            $k = $rec.GetType().InvokeMember('StringData', 'GetProperty', $null, $rec, @(1))
            $result[$k] = $rec.GetType().InvokeMember('StringData', 'GetProperty', $null, $rec, @(2))
        }
        [void]$view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null)
    } finally {   # つかんだままだと、このあとのインストールの邪魔になるので放す
        foreach ($o in $view, $db, $installer) { if ($o) { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($o) } }
    }
    return $result
}

# 製品コードで、入っているかを調べる(入っていなければ何も返さない)
function Get-InstalledByCode([string]$Code) {
    foreach ($root in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
                      'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
                      'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall') {
        $key = "$root\$Code"
        if (Test-Path -LiteralPath $key) { return (Get-ItemProperty -LiteralPath $key | Select-Object DisplayName, DisplayVersion, PSPath) }
    }
}

$word = if ($Uninstall) { 'アンインストール' } else { 'インストール' }
Write-Host "=== コワークストレージドライブ サイレント${word}の検証 ===" -ForegroundColor Cyan

# 1. .msi を調べる
if (-not (Test-Path -LiteralPath $MSI)) {
    Write-Host "[NG] .msi が見つかりません: $MSI" -ForegroundColor Red
    exit $EXIT_NG
}
if (-not (Test-InstallerSignature $MSI)) { exit $EXIT_NG }
try { $prop = Get-MsiProperty $MSI }
catch { Write-Host "[NG] .msi の中身を読めません: $($_.Exception.Message)" -ForegroundColor Red; exit $EXIT_NG }
$code = $prop['ProductCode']
Write-Host "  製品名      : $($prop['ProductName'])"
Write-Host "  バージョン  : $($prop['ProductVersion'])"
Write-Host "  製品コード  : $code"
Write-Host "  ALLUSERS    : $(if ($prop['ALLUSERS']) { $prop['ALLUSERS'] } else { '(指定なし)' })"
if (-not $code) { Write-Host '[NG] 製品コードを読めませんでした' -ForegroundColor Red; exit $EXIT_NG }

# 2. 流す前の状態
$before = Get-InstalledByCode $code
if ($Uninstall -and -not $before) { Write-Host '[SKIP] 入っていないので、消すものはありません。' -ForegroundColor Yellow; exit $EXIT_SKIP }
if (-not $Uninstall -and $before) {
    Write-Host "[SKIP] もう入っているので試せません: $($before.DisplayName) $($before.DisplayVersion)" -ForegroundColor Yellow
    Write-Host '       .\Coworktest.ps1 -Uninstall で消してから、もう一度流してください。' -ForegroundColor Yellow
    exit $EXIT_SKIP
}

# 3. 流す
$msiArgs = if ($Uninstall) { "/x $code /qn /norestart" } else { "/i `"$MSI`" /qn /norestart" }
$log = Join-Path $LOG_DIR ('Coworktest_{0}_{1:yyyyMMdd_HHmmss}.log' -f $env:COMPUTERNAME, (Get-Date))
try { [void][IO.Directory]::CreateDirectory($LOG_DIR); [IO.File]::WriteAllText($log, ''); $msiArgs += " /L*v `"$log`"" }
catch { $log = 'なし(書けないため)' }

Write-Host "`n実行します: msiexec.exe $msiArgs"
$sw = [Diagnostics.Stopwatch]::StartNew()
try { $p = Start-Process msiexec.exe -ArgumentList $msiArgs -PassThru -ErrorAction Stop }
catch { Write-Host "[NG] msiexec を実行できませんでした: $($_.Exception.Message)" -ForegroundColor Red; exit $EXIT_NG }
$null = $p.Handle   # これを読んでおかないと、終わったあとに終了コードを取れないことがある
while (-not $p.WaitForExit(5000)) {
    Write-Host ('  実行中... {0}秒' -f [int]$sw.Elapsed.TotalSeconds) -ForegroundColor DarkGray
    if ($sw.Elapsed.TotalMinutes -ge $WAIT_MIN) {
        Write-Host "[NG] $WAIT_MIN 分たっても終わりません。見えない画面で入力を待っている可能性があります。" -ForegroundColor Red
        Write-Host "     ログ: $log"
        exit $EXIT_NG
    }
}
$rc = $p.ExitCode

# 4. 結果
$meaning = switch ($rc) {
    0       { '成功' }
    3010    { '成功(再起動が必要)' }
    1641    { '成功(再起動が始まる)' }
    1602    { '途中でキャンセルされた' }
    1603    { 'インストール中に致命的なエラー' }
    1618    { 'ほかのインストールが動いている。終わってからやり直す' }
    1619    { '.msi を開けない' }
    1620    { '.msi が壊れているか、対応していない' }
    1625    { 'ポリシーで禁止されている' }
    1633    { 'このPCの種類(x64 など)に対応していない' }
    1638    { '別のバージョンがもう入っている' }
    default { 'ログを見てください' }
}
$after = Get-InstalledByCode $code
$rcOk  = $rc -in 0, 3010, 1641
$regOk = if ($Uninstall) { -not $after } else { [bool]$after }

Write-Host "`n--- 結果 ---" -ForegroundColor Cyan
Write-Host "  終了コード  : $rc … $meaning"
Write-Host "  アプリの一覧: $(if ($after) { "入っている($($after.DisplayName) $($after.DisplayVersion))" } else { '入っていない' })"
if ($after) { Write-Host "  入り方      : $(if ("$($after.PSPath)" -like '*HKEY_CURRENT_USER*') { '流したユーザーだけ' } else { 'PC全体(全ユーザー)' })" }
Write-Host ('  かかった時間: {0}秒' -f [int]$sw.Elapsed.TotalSeconds)
Write-Host "  ログ        : $log"

if ($rcOk -and $regOk) {
    Write-Host "`n[OK] サイレント${word}できました" -ForegroundColor Green
    if ($rc -ne 0) { exit $EXIT_RESTART }
    exit $EXIT_OK
}
if ($rcOk) { Write-Host "`n[NG] 終了コードは成功ですが、アプリの一覧が変わっていません" -ForegroundColor Red }
else       { Write-Host "`n[NG] サイレント${word}できませんでした。ログの「Return value 3」の少し上に原因が出ます" -ForegroundColor Red }
exit $EXIT_NG
