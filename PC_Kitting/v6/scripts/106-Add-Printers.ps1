<#
.SYNOPSIS
    キッティング用: Printers.csv に書いたネットワークプリンター(富士フイルム / 富士ゼロックスなど)をまとめて追加する。

.DESCRIPTION
    CSV の1行ごとに、次の順で追加する。
      1. ドライバーを入れる(pnputil で INF をドライバーストアに入れてから Add-PrinterDriver)
      2. IPアドレスのポートを作る(TCP/IP の標準ポート、RAW 9100、SNMP 有効。画面で追加したときと同じ)
      3. プリンターを作る
    ドライバー名が空の行は、INF に書かれている機種の一覧を出して番号で選ぶ。
    同じ名前のプリンター・ポート・ドライバーが既にあれば、作らずにそのまま使う。

.EXAMPLE
    .\106-Add-Printers.ps1

.EXAMPLE
    .\106-Add-Printers.ps1 -CsvPath .\Printers_営業部.csv

.NOTES
    管理者として開いたPowerShellで実行すること。
    ドライバーは富士フイルムBIのサイトから機種に合うものをダウンロードして展開しておく(.inf のあるフォルダ)。
    INFのパスは、相対パスなら scripts の1つ上のフォルダーから見た場所になる(例: installers\Printers\xxxx.inf)。
    プリンターはPC全体に追加されるので、どのユーザーでも使える。
#>
param(
    [string]$CsvPath = (Join-Path (Split-Path $PSScriptRoot) 'config\Printers.csv')
)

. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

function Exit-Script([int]$Code) {
    exit $Code
}

# INF に書かれている機種名(= ドライバー名)の一覧を取る
#   "機種名" = ... の形と、%文字列名% = ... の形([Strings] で名前を引く)の両方に対応
function Get-InfModelNames([string]$InfPath) {
    $lines = Get-Content -Path $InfPath -ErrorAction Stop
    $strings = @{}
    $inStrings = $false
    foreach ($l in $lines) {
        if ($l -match '^\s*\[(.+)\]') { $inStrings = ($Matches[1] -match '^Strings') ; continue }
        if ($inStrings -and $l -match '^\s*([^=;\s]+)\s*=\s*"([^"]*)"') { if (-not $strings.ContainsKey($Matches[1])) { $strings[$Matches[1]] = $Matches[2] } }
    }
    $names = foreach ($l in $lines) {
        if ($l -match '^\s*"([^"]+)"\s*=') { $Matches[1] }
        elseif ($l -match '^\s*%([^%]+)%\s*=\s*[^,]+,') { if ($strings.ContainsKey($Matches[1])) { $strings[$Matches[1]] } }
    }
    return @($names | Where-Object { $_ } | Sort-Object -Unique)
}

# Excel で保存したCSV(Shift-JIS)でも、メモ帳で保存したCSV(UTF-8)でも読めるようにする
function Read-TextAuto([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    try {
        $text = (New-Object Text.UTF8Encoding($false, $true)).GetString($bytes)
    } catch {
        $text = [Text.Encoding]::Default.GetString($bytes)
    }
    return $text.TrimStart([char]0xFEFF) -split "\r?\n"
}

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    Exit-Script 1
}

Write-Host '=== プリンターの追加 ===' -ForegroundColor Cyan

if (-not (Test-Path $CsvPath)) {
    Write-Host "一覧ファイルが見つかりません: $CsvPath" -ForegroundColor Red
    Exit-Script 1
}
$lines = Read-TextAuto $CsvPath | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') }
$rows = @($lines | ConvertFrom-Csv)
if ($rows.Count -eq 0) {
    Write-Host "一覧ファイルにプリンターが書かれていません: $CsvPath" -ForegroundColor Yellow
    Exit-Script 0
}

# 1. 中身の確認と、ドライバー名が空の行の機種選び
$plans = @()
$ng = $false   # 1台でも追加できない行があれば $true にして、最後に失敗で終わる
foreach ($r in $rows) {
    $name = "$($r.'表示名')".Trim()
    $ip   = "$($r.'IPアドレス')".Trim()
    $inf  = "$($r.'INFのパス')".Trim().Trim('"')
    $drv  = "$($r.'ドライバー名')".Trim()
    # 相対パスなら、scripts の1つ上のフォルダーから見た場所にする(USB のドライブ名が PC ごとに変わってもよいように)
    if ($inf -and -not [IO.Path]::IsPathRooted($inf)) { $inf = [IO.Path]::GetFullPath((Join-Path (Split-Path $PSScriptRoot) $inf)) }

    if (-not $name -or -not $ip) {
        Write-Host "[NG] 表示名かIPアドレスが空の行があります" -ForegroundColor Red; $ng = $true; continue
    }
    if ($ip -notmatch '^((25[0-5]|2[0-4]\d|1?\d?\d)(\.(?!$)|$)){4}$') {   # 0〜255 が4つか
        Write-Host "[NG] $name のIPアドレスの形が正しくありません: $ip" -ForegroundColor Red; $ng = $true; continue
    }
    if (-not $drv -or -not (Get-PrinterDriver -Name $drv -ErrorAction SilentlyContinue)) {
        if (-not $inf -or -not (Test-Path $inf)) {
            Write-Host "[NG] $name のINFが見つかりません: $inf" -ForegroundColor Red; $ng = $true; continue
        }
    }
    if (-not $drv) {
        $models = Get-InfModelNames $inf
        if ($models.Count -eq 0) {
            Write-Host "[NG] $name のINFから機種名を読み取れませんでした。CSVにドライバー名を書いてください。" -ForegroundColor Red; $ng = $true; continue
        }
        Write-Host "`n--- $name のドライバー(機種)を選んでください ---"
        for ($i = 0; $i -lt $models.Count; $i++) { Write-Host ("  {0}: {1}" -f ($i + 1), $models[$i]) }
        while ($true) {
            $n = (Read-Host '番号').Trim()
            if ($n -match '^\d+$' -and [int]$n -ge 1 -and [int]$n -le $models.Count) { $drv = $models[[int]$n - 1]; break }
        }
    }
    $plans += [pscustomobject]@{ Name = $name; IP = $ip; Inf = $inf; Driver = $drv }
}
if ($plans.Count -eq 0) { Exit-Script 1 }

Write-Host "`n--- この内容で追加します ---" -ForegroundColor Cyan
$plans | Select-Object @{ n = '表示名'; e = { $_.Name } }, @{ n = 'IPアドレス'; e = { $_.IP } }, @{ n = 'ドライバー'; e = { $_.Driver } } |
    Format-Table -AutoSize | Out-Host

# 2. 追加
foreach ($p in $plans) {
    Write-Host "`n--- $($p.Name) ---"
    try {
        # ドライバー
        if (Get-PrinterDriver -Name $p.Driver -ErrorAction SilentlyContinue) {
            Write-Host "  [SKIP] ドライバーは入っています: $($p.Driver)" -ForegroundColor Yellow
        } else {
            $out = pnputil.exe /add-driver "$($p.Inf)" /install
            if ($LASTEXITCODE -notin 0, 259, 3010, 1641) {   # 0 = 成功、259 = もう入っている、3010 / 1641 = 成功(再起動が必要)
                throw "ドライバーを登録できませんでした(pnputil 終了コード: $LASTEXITCODE)。INF: $($p.Inf)`n$($out -join "`n")"
            }
            Add-PrinterDriver -Name $p.Driver -ErrorAction Stop
            Write-Host "  [OK] ドライバーを入れました: $($p.Driver)" -ForegroundColor Green
        }

        # ポート
        $port = $p.IP   # 画面で追加したときと同じく、ポート名はIPアドレスそのまま
        if (Get-PrinterPort -Name $port -ErrorAction SilentlyContinue) {
            Write-Host "  [SKIP] ポートはあります: $port" -ForegroundColor Yellow
        } else {
            Add-PrinterPort -Name $port -PrinterHostAddress $p.IP -SNMP 1 -SNMPCommunity 'public' -ErrorAction Stop   # 画面と同じく SNMP を有効
            Write-Host "  [OK] ポートを作りました: $port" -ForegroundColor Green
        }

        # プリンター
        $exist = Get-Printer -Name $p.Name -ErrorAction SilentlyContinue
        if ($exist -and $exist.PortName -ne $port) {
            throw "同じ名前のプリンターが、別の接続先($($exist.PortName))で登録されています。Printers.csv か、登録済みのプリンターを直してください。"
        } elseif ($exist) {
            Write-Host "  [SKIP] プリンターは既にあります: $($p.Name)" -ForegroundColor Yellow
        } else {
            Add-Printer -Name $p.Name -DriverName $p.Driver -PortName $port -ErrorAction Stop
            Write-Host "  [OK] プリンターを追加しました: $($p.Name)" -ForegroundColor Green
        }
    } catch {
        Write-Host "  [NG] $($_.Exception.Message)" -ForegroundColor Red
        $ng = $true
    }
}

Write-Host "`n--- このPCのプリンター ---"
Get-Printer | Sort-Object Name | Select-Object Name, DriverName, PortName | Format-Table -AutoSize | Out-Host
if ($ng) { Exit-Script 1 }
Exit-Script 0
