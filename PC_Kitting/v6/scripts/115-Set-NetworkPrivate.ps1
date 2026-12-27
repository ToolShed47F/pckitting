<#
.SYNOPSIS
    キッティング用: 社内のネットワークを「パブリック」から「プライベート」にする。Wi-Fi は SSID で指定する。

.DESCRIPTION
    設定 →「ネットワークとインターネット」→ 接続のプロパティ →「ネットワーク プロファイルの種類」を
    「プライベート ネットワーク」にするのと同じ。
    パブリックになっている接続のうち、次のものだけをプライベートにする。
      - Wi-Fi  … config\PrivateSSID.txt に書いた SSID と名前が同じもの
      - 有線LAN … LANケーブルでつながっているもの(SSID が無いので、$INCLUDE_WIRED でまとめて決める)
    それ以外(書いていない Wi-Fi、VPN、仮想ネットワーク)は変えない。

.EXAMPLE
    .\115-Set-NetworkPrivate.ps1

.NOTES
    管理者として開いたPowerShellで実行すること。
    PrivateSSID.txt には、SSID を1行に1つ書く(大文字と小文字は区別する)。# で始まる行と空行は読まない。
    設定されるのは今つながっているネットワークだけ。あとで初めてつなぐWi-Fiなどは、そのとき改めて設定する。
#>
param(
    [string]$ListPath = (Join-Path (Split-Path $PSScriptRoot) 'config\PrivateSSID.txt')
)

. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$INCLUDE_WIRED = $true   # 有線LANもプライベートにする。変えないなら $false

$CATEGORY_JA = @{ Public = 'パブリック'; Private = 'プライベート'; DomainAuthenticated = 'ドメイン' }

function Show-Profiles($Profiles) {
    $Profiles | Select-Object @{ n = 'アダプター'; e = { $_.InterfaceAlias } },
                              @{ n = 'ネットワーク名'; e = { $_.Name } },
                              @{ n = '種類'; e = { $CATEGORY_JA["$($_.NetworkCategory)"] } } |
        Format-Table -AutoSize | Out-Host
}

# つなぎ方を返す(Wi-Fi / 有線LAN / その他)
function Get-ConnectionKind($Connection) {
    $a = Get-NetAdapter -InterfaceIndex $Connection.InterfaceIndex -ErrorAction SilentlyContinue
    if (-not $a -or $a.Virtual) { return 'その他' }
    switch ("$($a.PhysicalMediaType)") {
        'Native 802.11' { return 'Wi-Fi' }
        '802.3'         { return '有線LAN' }
        default         { return 'その他' }
    }
}

# 一覧に書いた SSID か(Windows は同じ名前を2回目から「社内WiFi 2」のように番号付きにするので、それも同じとみなす)
function Test-ListedSsid([string]$Name) {
    foreach ($s in $ssids) {
        if ($Name -cmatch ('^' + [regex]::Escape($s) + '( \d+)?$')) { return $true }
    }
    return $false
}

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    exit 1
}

Write-Host '=== ネットワークをプライベートにする ===' -ForegroundColor Cyan

$all = @(Get-NetConnectionProfile)
if ($all.Count -eq 0) {
    Write-Host 'つながっているネットワークがありません。LANケーブルかWi-Fiをつないでから実行してください。' -ForegroundColor Yellow
    exit 1
}
Write-Host "`n--- 今つながっているネットワーク ---"
Show-Profiles $all

$public = @($all | Where-Object NetworkCategory -eq 'Public')
if ($public.Count -eq 0) {
    Write-Host 'パブリックのネットワークはありません。変更は不要です。' -ForegroundColor Green
    exit 0
}

# プライベートにする SSID を読む
$ssids = @()
if (Test-Path -LiteralPath $ListPath) {
    $ssids = @(Get-Content -LiteralPath $ListPath -Encoding UTF8 |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and -not $_.StartsWith('#') })
}

# パブリックのものを、変えるものと変えないものに分ける
$ng = $false
$targets = @()
foreach ($p in $public) {
    $kind = Get-ConnectionKind $p
    if ($kind -eq 'Wi-Fi' -and $ssids.Count -eq 0) {
        Write-Host "[NG] $($p.Name): プライベートにする SSID が書かれていません: $ListPath" -ForegroundColor Red
        Write-Host '     社内 Wi-Fi の SSID を1行に1つ書いてから、もう一度実行してください。' -ForegroundColor Red
        $ng = $true
    } elseif (($kind -eq 'Wi-Fi' -and (Test-ListedSsid $p.Name)) -or ($kind -eq '有線LAN' -and $INCLUDE_WIRED)) {
        $targets += $p
    } else {
        Write-Host "[SKIP] $($p.InterfaceAlias)($($p.Name))は対象ではないので、パブリックのままにします" -ForegroundColor Yellow
    }
}
if ($targets.Count -eq 0) {
    if ($ng) { exit 1 }
    Write-Host 'プライベートにするネットワークはありません。何も変更していません。' -ForegroundColor Yellow
    exit 0
}

Write-Host "--- プライベートにするもの ---" -ForegroundColor Cyan
$targets | ForEach-Object { Write-Host "  $($_.InterfaceAlias)($($_.Name))" }

foreach ($t in $targets) {
    try {
        Set-NetConnectionProfile -InterfaceIndex $t.InterfaceIndex -NetworkCategory Private -ErrorAction Stop
        Write-Host "[OK] $($t.InterfaceAlias)($($t.Name))をプライベートにしました" -ForegroundColor Green
    } catch {
        Write-Host "[NG] $($t.InterfaceAlias)を変更できませんでした: $($_.Exception.Message)" -ForegroundColor Red
        $ng = $true
    }
}

Write-Host "`n--- 変更後 ---"
Show-Profiles @(Get-NetConnectionProfile)
if ($ng) { exit 1 }
exit 0
