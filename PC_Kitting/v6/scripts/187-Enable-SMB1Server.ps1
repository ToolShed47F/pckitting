<#
.SYNOPSIS
    SMB1.0 の「サーバー」機能だけを有効化する(クライアントと自動削除はオフにする)。

.DESCRIPTION
    SMB1 でしか通信できない旧機器・旧サーバーに接続する必要がある場合向け。
    流せば、聞かずに有効にする。要らないPCでは「0_流す手順を選ぶ.bat」で 187 をオフにする。
      1) オプション機能「SMB 1.0/CIFS File Sharing Support」のサーバー部分を有効化
         (-All で親 SMB1Protocol も依存として有効化)
         親を有効にするとクライアントと自動削除も一緒にオンになるので、そのあとその2つをオフに戻す。
         結果、「Windows の機能」ではサーバーだけにチェックが入った状態になる。
      2) Set-SmbServerConfiguration でサーバーの SMB1 プロトコルを有効化(LanmanServer)
    1) の機能導入は再起動が必要。導入直後(再起動前)は 2) がエラー(1243)になることがあるので、
    そのときは同じ設定をレジストリ(LanmanServer\Parameters の SMB1 = 1)に直接書いておく。
    再起動すると読み込まれるので、もう一度流さなくてよい。

.NOTES
    管理者として開いたPowerShellで実行すること。クライアントOS(Windows 10/11)向け。
    Windows Server では機能名が異なるため Install-WindowsFeature FS-SMB1 を使うこと。
    無効化に戻す場合:
      Disable-WindowsOptionalFeature -Online -FeatureName SMB1Protocol-Server -NoRestart
      Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force
#>
#requires -RunAsAdministrator
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$ErrorActionPreference = 'Stop'
$SERVER_KEY = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'   # SMB サーバーの設定の場所

function Exit-Script([int]$Code) {
    exit $Code
}

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    Exit-Script 1
}

Write-Host '=== SMB1.0 サーバーを有効化 ===' -ForegroundColor Cyan

if ((Get-SmbServerConfiguration).RequireSecuritySignature) {
    Write-Host '[注意] このPCは SMB 署名が必須の設定です(Windows 11 24H2 以降の Pro の既定)。' -ForegroundColor Yellow
    Write-Host '       署名に対応していない複合機からは、SMB1 を有効にしても接続できません。' -ForegroundColor Yellow
}

$needRestart = $false

# 1) オプション機能のサーバー部分を有効化
try {
    $feat = Get-WindowsOptionalFeature -Online -FeatureName SMB1Protocol-Server
    if ($feat.State -ne 'Enabled') {
        Write-Host 'SMB1Protocol-Server を有効化します...'
        $r = Enable-WindowsOptionalFeature -Online -FeatureName SMB1Protocol-Server -All -NoRestart
        if ($r.RestartNeeded) { $needRestart = $true }
    } else {
        Write-Host 'SMB1Protocol-Server は既に有効です。'
    }
} catch {
    Write-Host "[NG] 機能の有効化に失敗しました: $($_.Exception.Message)" -ForegroundColor Red
    Exit-Script 1
}

# 1') 親と一緒にオンになるクライアントと自動削除をオフに戻す(サーバーだけにする)
foreach ($off in 'SMB1Protocol-Client', 'SMB1Protocol-Deprecation') {
    try {
        $f = Get-WindowsOptionalFeature -Online -FeatureName $off
        if ($f.State -ne 'Disabled') {
            Write-Host "$off をオフにします..."
            $r = Disable-WindowsOptionalFeature -Online -FeatureName $off -NoRestart
            if ($r.RestartNeeded) { $needRestart = $true }
        }
    } catch {
        Write-Host "[NG] $off をオフにできませんでした: $($_.Exception.Message)" -ForegroundColor Red
        Exit-Script 1
    }
}

# 2) サーバーの SMB1 プロトコルを有効化
#    機能導入直後(再起動前)は「指定されたサービスはありません(1243)」になることがあるため、
#    その場合は同じ設定をレジストリに書いておき、再起動で反映させる。
try {
    Set-SmbServerConfiguration -EnableSMB1Protocol $true -Force -ErrorAction Stop
    Write-Host 'サーバー設定 EnableSMB1Protocol を有効化しました。' -ForegroundColor Green
} catch {
    if (-not $needRestart) {   # 再起動待ちでもないのに失敗したなら、本当の失敗
        Write-Host "[NG] サーバー設定を変えられませんでした: $($_.Exception.Message)" -ForegroundColor Red
        Exit-Script $EXIT_NG
    }
    try {
        Set-ItemProperty -LiteralPath $SERVER_KEY -Name SMB1 -Value 1 -Type DWord -ErrorAction Stop
        Write-Host 'サーバー設定を書き込みました。再起動すると有効になります。' -ForegroundColor Green
    } catch {
        Write-Host "[NG] サーバー設定を書き込めませんでした: $($_.Exception.Message)" -ForegroundColor Red
        Exit-Script $EXIT_NG
    }
}

# 結果(FeatureName は配列不可。1件ずつ取得する)
Write-Host "`n--- 結果 ---" -ForegroundColor Cyan
foreach ($n in 'SMB1Protocol', 'SMB1Protocol-Server', 'SMB1Protocol-Client', 'SMB1Protocol-Deprecation') {
    $f = Get-WindowsOptionalFeature -Online -FeatureName $n
    '{0,-22}: {1}' -f $f.FeatureName, $f.State | Write-Host
}
try {
    Write-Host ("Server EnableSMB1Protocol : {0}" -f (Get-SmbServerConfiguration).EnableSMB1Protocol)
} catch { }

if ($needRestart) {
    Write-Host "`n[OK] 設定しました。再起動すると有効になります。" -ForegroundColor Yellow
    Exit-Script $EXIT_RESTART
} else {
    Write-Host "`n[OK] 完了。" -ForegroundColor Green
}
Exit-Script 0
