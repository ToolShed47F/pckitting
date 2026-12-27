<#
.SYNOPSIS
    キッティング用: 各スクリプトから共通で使う関数をまとめたファイル。単独では何もしない。

.DESCRIPTION
    使う側のスクリプトは、先頭で次の1行を書いて読み込む。
        . (Join-Path $PSScriptRoot 'Kitting-Common.ps1')

    各スクリプトの終了コードは、次の4つにそろえる(Run-Kitting.ps1 がこれを見て結果を表示する)。
        0    … 成功(すでに設定済みで、変更が要らなかったときも含む)
        1    … 失敗
        2    … とばした(担当者が中止した、このPCには関係ない など)
        3010 … 成功。ただし再起動すると反映される
#>

$EXIT_OK      = 0
$EXIT_NG      = 1
$EXIT_SKIP    = 2
$EXIT_RESTART = 3010

# 管理者として実行しているか
function Test-KittingAdmin {
    $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# PC名を変えて、まだ再起動していないか(再起動するまで $env:COMPUTERNAME は前の名前のまま)
function Test-KittingRenamePending {
    $new = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' -ErrorAction SilentlyContinue).ComputerName
    return [bool]($new -and $new -ne $env:COMPUTERNAME)
}

# Y か N が入力されるまで聞く(全角でもよい)
function Read-KittingYesNo([string]$Message) {
    while ($true) {
        $a = (Read-Host "$Message (Y/N)").Trim()
        if ($a -match '^[yYｙＹ]$') { return $true }
        if ($a -match '^[nNｎＮ]$') { return $false }
    }
}

# 103 で作った使用者ユーザーを覚えておくファイル(200 が scan フォルダーを作る相手を自動で選ぶのに使う)
#   PC には残さず、キッティングのフォルダー(USB)の log に書く。
#   名前はあとで変わることがあるので、変わらない番号(SID)を1行に1人ずつ書く。
#   SID は PC ごとに違うので、何台分たまっても、このPCの使用者だけが見つかる。
$KITTING_USER_FILE = Join-Path (Split-Path $PSScriptRoot) 'log\使用者の記録.txt'

function Save-KittingMainUser([string]$Name) {
    $sid = (Get-LocalUser -Name $Name -ErrorAction Stop).SID.Value
    [void][IO.Directory]::CreateDirectory((Split-Path $KITTING_USER_FILE))
    Add-Content -LiteralPath $KITTING_USER_FILE -Value $sid -Encoding UTF8 -ErrorAction Stop
}

# 覚えてある使用者ユーザーを返す。覚えていない、またはもういないときは $null
function Get-KittingMainUser {
    if (-not (Test-Path -LiteralPath $KITTING_USER_FILE)) { return $null }
    $sids = @(Get-Content -LiteralPath $KITTING_USER_FILE -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^S-1-5-21-[\d-]+$' })
    for ($i = $sids.Count - 1; $i -ge 0; $i--) {   # 新しいものから探す
        $u = Get-LocalUser -SID $sids[$i] -ErrorAction SilentlyContinue
        if ($u) { return $u }
    }
    return $null
}

# 番号かユーザー名で1人を選んでもらう(どちらでもよい)。Enter だけなら $null を返す
function Select-KittingUser([string]$Message, $Users) {
    while ($true) {
        $a = (Read-Host $Message).Trim()
        if (-not $a) { return $null }
        $byName = $Users | Where-Object { $_.Name -eq $a } | Select-Object -First 1
        if ($byName) { return $byName }
        if ($a -match '^\d{1,3}$' -and [int]$a -ge 1 -and [int]$a -le $Users.Count) { return $Users[[int]$a - 1] }
        Write-Host "  一覧にありません: $a" -ForegroundColor Yellow
    }
}

# reg.exe を実行して、成功したら $true を返す
function Invoke-KittingReg {
    $ErrorActionPreference = 'Continue'   # reg.exe のエラー表示で止まらないように、この関数の中だけ変える
    & reg.exe @args 2>$null | Out-Null
    return ($LASTEXITCODE -eq 0)
}

# 既定のユーザー(このあと初めてログオンするユーザーのひな形)の設定を開いて、$Action を実行し、必ず閉じる。
#   $Action の中では Registry::HKEY_USERS\KittingDefault が、既定のユーザーの HKCU にあたる。
#   開けない・閉じられないときは例外を投げる(呼ぶ側の catch で失敗として扱う)。
#   閉じられないまま新しいユーザーがログオンすると、ユーザーフォルダーを正しく作れないため、閉じ忘れは失敗にする。
function Invoke-DefaultUserHive([scriptblock]$Action) {
    $mount = 'HKU\KittingDefault'
    $file  = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'

    # 前回の途中終了で開いたままなら、先に閉じる
    if (Test-Path -LiteralPath 'Registry::HKEY_USERS\KittingDefault') { [void](Invoke-KittingReg unload $mount) }

    if (-not (Invoke-KittingReg load $mount $file)) {
        throw "既定のユーザーの設定ファイルを開けませんでした: $file"
    }
    try {
        & $Action
    } finally {
        $closed = $false
        for ($try = 1; $try -le 10 -and -not $closed; $try++) {
            [GC]::Collect()
            [GC]::WaitForPendingFinalizers()
            $closed = Invoke-KittingReg unload $mount
            if (-not $closed) { Start-Sleep -Milliseconds 500 }
        }
        if (-not $closed) {
            throw '既定のユーザーの設定ファイルを閉じられませんでした。PCを再起動して、この手順をもう一度実行してください。'
        }
    }
}

# インストーラーの電子署名を調べて表示する。中身が書き換えられている(署名と合わない)ときだけ $false を返す
function Test-InstallerSignature([string]$Path) {
    if ([IO.Path]::GetExtension($Path) -notin '.exe', '.msi') { return $true }
    $sig = Get-AuthenticodeSignature -LiteralPath $Path
    switch ("$($sig.Status)") {
        'Valid'        { Write-Host "  署名: OK($($sig.SignerCertificate.Subject))" -ForegroundColor DarkGray; return $true }
        'HashMismatch' { Write-Host "[NG] 署名と中身が合いません(壊れているか、書き換えられています): $Path" -ForegroundColor Red; return $false }
        default        { Write-Host "  署名: 確認できません($($sig.Status))" -ForegroundColor Yellow; return $true }
    }
}

# 入っているアプリから、名前に $Name を含むものを探す
function Get-InstalledApp([string]$Name) {
    if (-not $Name) { return }
    Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                     'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                     'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like "*$Name*" } |
        Select-Object DisplayName, DisplayVersion -Unique
}

function Show-InstalledApp($Items) {
    $Items | Select-Object @{ n = '名前'; e = { $_.DisplayName } }, @{ n = 'バージョン'; e = { $_.DisplayVersion } } |
        Format-Table -AutoSize | Out-Host
}

# Windows に登録されているアプリの短い名前か(msedge.exe など)
function Test-AppPath([string]$Name) {
    if (-not $Name -or $Name -match '[\\/]') { return $false }
    if ($Name -notmatch '\.exe$') { $Name = "$Name.exe" }
    foreach ($root in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths',
                      'HKCU:\Software\Microsoft\Windows\CurrentVersion\App Paths') {
        if (Test-Path -LiteralPath (Join-Path $root $Name)) { return $true }
    }
    return $false
}

# 手作業の手順: 画面を開く → 担当者が操作する → Enter で次へ。終了コードを返す
#   Title     … 画面の見出し
#   Open      … 開くもの。次のどれでもよい
#                 インストーラーの場所(scripts フォルダーから見た場所か、フルパス)
#                 設定画面(ms-settings:printers など)、登録済みのアプリ(msedge.exe など)
#                 ストアのアプリ(shell:AppsFolder\... 。ID は Get-StartApps で調べる)
#   Guide     … 担当者に見せる作業の説明
#   OpenArgs  … 開くときに渡す引数(要らなければ省略)
#   CheckName … 「インストールされているアプリ」に出る名前の一部。
#               書くと、もう入っていれば何もせず、作業のあとに入ったかを確かめる(要らなければ省略)
function Invoke-ManualStep {
    param(
        [Parameter(Mandatory = $true)][string]$Title,
        [Parameter(Mandatory = $true)][string]$Open,
        [Parameter(Mandatory = $true)][string]$Guide,
        [string]$OpenArgs  = '',
        [string]$CheckName = ''
    )
    Write-Host "=== $Title(手作業) ===" -ForegroundColor Cyan

    # 1. もう入っていれば何もしない
    $before = @(Get-InstalledApp $CheckName)
    if ($before.Count -gt 0) {
        Write-Host "[OK] 「$CheckName」はもう入っています" -ForegroundColor Green
        Show-InstalledApp $before
        return $EXIT_OK
    }

    # 2. 開くものを確かめる(ms-settings: や shell: で始まるものは、そのまま開く)
    $target = $Open
    if ($target -notmatch '^[a-zA-Z][a-zA-Z0-9+.-]+:(?!\\)') {
        if (-not [IO.Path]::IsPathRooted($target)) {
            $local = Join-Path $PSScriptRoot $target
            $isKnownApp = (Test-AppPath $target) -or [bool](Get-Command $target -CommandType Application -ErrorAction SilentlyContinue)
            if ((Test-Path -LiteralPath $local) -or -not $isKnownApp) { $target = $local }
        }
        if ([IO.Path]::IsPathRooted($target)) {
            if (-not (Test-Path -LiteralPath $target)) {
                Write-Host "[NG] 開くものが見つかりません: $target" -ForegroundColor Red
                return $EXIT_NG
            }
            $target = (Resolve-Path -LiteralPath $target).ProviderPath
            if (-not (Test-InstallerSignature $target)) { return $EXIT_NG }
        }
    }

    # 3. 開く
    Write-Host "開きます: $target $OpenArgs"
    try {
        if ($OpenArgs) { Start-Process -FilePath $target -ArgumentList $OpenArgs -ErrorAction Stop }
        else           { Start-Process -FilePath $target -ErrorAction Stop }
    } catch {
        Write-Host "[NG] 開けませんでした: $($_.Exception.Message)" -ForegroundColor Red
        return $EXIT_NG
    }

    # 4. 画面で作業してもらう
    Write-Host ''
    Write-Host $Guide -ForegroundColor Yellow
    do {   # Enter だけか Y なら完了、N なら失敗。それ以外は打ち間違いとみなして聞き直す
        $a = (Read-Host '終わったら Enter(うまくいかなかったときは N を入れて Enter)').Trim()
    } until ($a -match '^[yYｙＹnNｎＮ]?$')
    if ($a -match '^[nNｎＮ]$') {
        Write-Host "[NG] $Title はうまくいかなかったので、失敗として記録します" -ForegroundColor Red
        return $EXIT_NG
    }

    # 5. 入ったか確かめる
    if (-not $CheckName) {
        Write-Host "[OK] $Title を終えました" -ForegroundColor Green
        return $EXIT_OK
    }
    $after = @(Get-InstalledApp $CheckName)
    if ($after.Count -gt 0) {
        Write-Host "[OK] $Title を終えました" -ForegroundColor Green
        Show-InstalledApp $after
        return $EXIT_OK
    }
    Write-Host "[NG] 「$CheckName」が、入っているアプリの一覧に見つかりません" -ForegroundColor Red
    return $EXIT_NG
}
