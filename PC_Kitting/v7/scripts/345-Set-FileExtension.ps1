<#
.SYNOPSIS
    キッティング用: エクスプローラーでファイルの拡張子を表示する。

.DESCRIPTION
    ユーザーごとの設定なので、第3段(使用者ユーザー)で実行する。管理者でなくてよい。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$KEY = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'

Write-Host '=== ファイルの拡張子を表示する ===' -ForegroundColor Cyan
try {
    $now = (Get-ItemProperty -LiteralPath $KEY -Name HideFileExt -ErrorAction SilentlyContinue).HideFileExt
    if ($now -eq 0) {
        Write-Host '[OK] もう表示する設定になっています。変更は不要です。' -ForegroundColor Green
        exit $EXIT_OK
    }
    if (-not (Test-Path -LiteralPath $KEY)) { New-Item -Path $KEY -Force -ErrorAction Stop | Out-Null }
    Set-ItemProperty -LiteralPath $KEY -Name HideFileExt -Value 0 -Type DWord -ErrorAction Stop   # 0 = 表示する

    # 開いているエクスプローラーに、設定が変わったことを知らせる
    Add-Type -Namespace KittingExplorer -Name Native -MemberDefinition @"
[DllImport("shell32.dll")]
public static extern void SHChangeNotify(int eventId, uint flags, IntPtr item1, IntPtr item2);
"@
    [KittingExplorer.Native]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)

    Write-Host "[OK] $env:USERNAME のファイルの拡張子を表示するようにしました" -ForegroundColor Green
    exit $EXIT_OK
} catch {
    Write-Host "[NG] 設定できませんでした: $($_.Exception.Message)" -ForegroundColor Red
    exit $EXIT_NG
}
