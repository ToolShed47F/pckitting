# Windows 11 / PowerShell 5.1
# JSHSM3U.TTFを全ユーザー向けにインストール

. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む
$ErrorActionPreference = 'Stop'

try {

    # フォントファイルの場所
    $source = Join-Path (Split-Path $PSScriptRoot) 'installers\JSHSM3U.TTF'

    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "フォントファイルが見つかりません: $source"
    }

    # 管理者権限の確認
    if (-not (Test-KittingAdmin)) { throw 'PowerShellを「管理者として実行」で開き直してください。' }

    # フォント名を取得
    Add-Type -AssemblyName System.Drawing

    $fontCollection = New-Object System.Drawing.Text.PrivateFontCollection

    try {

        $fontCollection.AddFontFile($source)

        if ($fontCollection.Families.Count -eq 0) {
            throw "フォント名を取得できません。"
        }

        $fontName = $fontCollection.Families[0].Name

    }
    finally {
        $fontCollection.Dispose()
    }

    # インストール先
    $destination = Join-Path $env:WINDIR 'Fonts\JSHSM3U.TTF'

    # レジストリ
    $registryPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts'

    $registryName = "$fontName (TrueType)"

    # インストール内容の表示
    Write-Host ""
    Write-Host "===== フォントインストール =====" -ForegroundColor Cyan

    Write-Host "フォント名 : $fontName"
    Write-Host "コピー元   : $source"
    Write-Host "コピー先   : $destination"
    Write-Host "対象       : 全ユーザー"

    Write-Host "================================"
    Write-Host ""

    # フォントファイルをコピー
    # 同じ中身のファイルがもうあれば、コピーしない(使用中のフォントは上書きできずエラーになるため)
    $same = (Test-Path -LiteralPath $destination) -and
            ((Get-FileHash -LiteralPath $source).Hash -eq (Get-FileHash -LiteralPath $destination).Hash)
    # レジストリにも登録されていれば、することはない
    $isRegistered = @((Get-ItemProperty -LiteralPath $registryPath).PSObject.Properties |
        Where-Object { $_.Value -eq 'JSHSM3U.TTF' -or $_.Value -eq $destination }).Count -gt 0
    if ($same -and $isRegistered) {
        Write-Host "[OK] フォントはもう入っています: $destination" -ForegroundColor Green
        exit 0
    }
    if ($same) {
        Write-Host '同じフォントがもう入っているので、コピーはしません。'
    }
    else {
        Copy-Item -LiteralPath $source -Destination $destination -Force
    }

    # レジストリに登録
    New-ItemProperty `
        -Path $registryPath `
        -Name $registryName `
        -Value 'JSHSM3U.TTF' `
        -PropertyType String `
        -Force | Out-Null

    # Windowsにフォント変更を通知
    if (-not ('FontChangeNotifier' -as [type])) {

        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class FontChangeNotifier
{
    [DllImport("user32.dll", SetLastError = true)]
    public static extern IntPtr SendMessageTimeout(
        IntPtr hWnd,
        uint msg,
        IntPtr wParam,
        IntPtr lParam,
        uint flags,
        uint timeout,
        out IntPtr result
    );
}
'@

    }

    $result = [IntPtr]::Zero

    [void][FontChangeNotifier]::SendMessageTimeout(
        [IntPtr]0xffff,
        0x001D,
        [IntPtr]::Zero,
        [IntPtr]::Zero,
        0x0002,
        3000,
        [ref]$result
    )

    Write-Host ""
    Write-Host "フォントのインストールが完了しました。" `
        -ForegroundColor Green

    Write-Host "再起動すると使えるようになります。"

}
catch {

    Write-Host ""
    Write-Host "エラーが発生しました。" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red

    exit $EXIT_NG
}
exit $EXIT_RESTART   # 登録したフォントは、再起動すると読み込まれる
