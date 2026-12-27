<#
.SYNOPSIS
    キッティング用: 複合機のスキャンの保存先フォルダ(ユーザーフォルダ直下の scan)を作り、そのユーザーだけが使えるように共有する。

.DESCRIPTION
    1. 103 で作った使用者ユーザーに決める。わからないときは一覧から選んでもらう(C:\Users\ユーザー名 のフォルダがあるユーザーだけ)
    2. C:\Users\ユーザー名\scan を作る
    3. 共有名 scan で共有し、共有のアクセス許可を「そのユーザーだけフルコントロール」にする
       複合機のアドレス帳には、このユーザーの名前とパスワードを登録する。
       (ユーザーフォルダーの中は、もともと本人と管理者しか書き込めないので、Everyone を許可しても使える人は増えない)

.EXAMPLE
    .\200-New-ScanFolder.ps1

.NOTES
    管理者として開いたPowerShellで実行すること。
    使用者ユーザーで一度ログオンして、C:\Users\ユーザー名 ができてから実行すること
    (無いうちにフォルダを作ると、あとでログオンしたとき別名のユーザーフォルダができてしまう)。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$FOLDER_NAME = 'scan'
$SHARE_NAME  = 'scan'
$SID_EVERYONE = 'S-1-1-0'

function Exit-Script([int]$Code) {
    exit $Code
}

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    Exit-Script 1
}

Write-Host '=== スキャンの保存先フォルダ(scan)を作って共有する ===' -ForegroundColor Cyan

# Everyone の名前(OSの言語に関係なくSIDから引く)
$everyone = (New-Object Security.Principal.SecurityIdentifier($SID_EVERYONE)).Translate([Security.Principal.NTAccount]).Value

# 1. ユーザーを選ぶ(ユーザーフォルダがあるローカルユーザー)
$profiles = @(Get-CimInstance Win32_UserProfile | Where-Object { -not $_.Special -and $_.LocalPath -like 'C:\Users\*' } |
    ForEach-Object {
        $u = Get-LocalUser -SID $_.SID -ErrorAction SilentlyContinue
        if ($u) { [pscustomobject]@{ Name = $u.Name; Path = $_.LocalPath } }
    } | Sort-Object Name)

if ($profiles.Count -eq 0) {
    Write-Host 'ユーザーフォルダのあるローカルユーザーがいません。使用者ユーザーで一度ログオンしてから実行してください。' -ForegroundColor Yellow
    Exit-Script 1
}

# 103 で作った使用者がわかれば、その人に決める。わからないときだけ、一覧から選んでもらう
$mainUser = Get-KittingMainUser
$autoSelected = [bool]$mainUser
if ($mainUser) {
    $target = $profiles | Where-Object { $_.Name -eq $mainUser.Name } | Select-Object -First 1
    if (-not $target) {
        Write-Host "[NG] $($mainUser.Name) は、まだ一度もログオンしていません。一度ログオンしてから実行してください。" -ForegroundColor Red
        Exit-Script $EXIT_NG
    }
    Write-Host "  使用者(103 で作ったユーザー): $($target.Name)"
} else {
    Write-Host "`n--- ユーザーフォルダのあるユーザー ---"
    for ($i = 0; $i -lt $profiles.Count; $i++) { Write-Host ("  {0}: {1}  ({2})" -f ($i + 1), $profiles[$i].Name, $profiles[$i].Path) }
    Write-Host '  ※ 一覧にいないユーザーは、まだ一度もログオンしていません。一度ログオンしてから実行してください。'
    $target = Select-KittingUser 'scan フォルダを作るユーザーの番号か名前(Enterだけで中止)' $profiles
    if (-not $target) { Write-Host '中止しました。何も変更していません。' -ForegroundColor Yellow; Exit-Script $EXIT_SKIP }
}

$folder  = Join-Path $target.Path $FOLDER_NAME
$account = "$env:COMPUTERNAME\$($target.Name)"   # 共有を使えるユーザー(PC名の変更が再起動待ちでも、今の名前で指定する。画面には前のPC名を出さない)

# 共有名がほかのフォルダで使われていないか
$existingShare = Get-SmbShare -Name $SHARE_NAME -ErrorAction SilentlyContinue
if ($existingShare -and $existingShare.Path -ne $folder) {
    Write-Host "共有名 $SHARE_NAME は、別のフォルダ($($existingShare.Path))で使われています。先にそちらの共有を外してください。" -ForegroundColor Red
    Exit-Script 1
}

Write-Host "`n--- この内容で設定します ---" -ForegroundColor Cyan
Write-Host "  フォルダ: $folder"
Write-Host "  共有名: $SHARE_NAME"
Write-Host "  共有のアクセス許可: $($target.Name) フルコントロール"
if (-not $autoSelected -and -not (Read-KittingYesNo "$($target.Name) のフォルダーに作ります。よろしいですか?")) {
    Write-Host '中止しました。何も変更していません。' -ForegroundColor Yellow
    Exit-Script $EXIT_SKIP
}

$ng = $false

# 2. フォルダ
try {
    if (Test-Path -LiteralPath $folder) {
        Write-Host "[SKIP] フォルダは既にあります: $folder" -ForegroundColor Yellow
    } else {
        New-Item -Path $folder -ItemType Directory -ErrorAction Stop | Out-Null
        Write-Host "[OK] フォルダを作りました: $folder" -ForegroundColor Green
    }
} catch {
    Write-Host "[NG] フォルダを作れませんでした: $($_.Exception.Message)" -ForegroundColor Red
    Exit-Script 1
}

# 3. 共有
try {
    if ($existingShare) {
        Grant-SmbShareAccess -Name $SHARE_NAME -AccountName $account -AccessRight Full -Force -ErrorAction Stop | Out-Null
        # 前のバージョンで付けた Everyone の許可があれば外す
        if (Get-SmbShareAccess -Name $SHARE_NAME | Where-Object AccountName -eq $everyone) {
            Revoke-SmbShareAccess -Name $SHARE_NAME -AccountName $everyone -Force -ErrorAction Stop | Out-Null
        }
        Write-Host "[OK] 共有 $SHARE_NAME は既にあるので、アクセス許可を $($target.Name) だけにしました" -ForegroundColor Green
    } else {
        New-SmbShare -Name $SHARE_NAME -Path $folder -FullAccess $account -ErrorAction Stop | Out-Null
        Write-Host "[OK] $SHARE_NAME として共有しました($($target.Name) フルコントロール)" -ForegroundColor Green
    }
} catch {
    Write-Host "[NG] 共有できませんでした: $($_.Exception.Message)" -ForegroundColor Red
    $ng = $true
}

Write-Host "`n--- 確認 ---"
Get-SmbShare -Name $SHARE_NAME -ErrorAction SilentlyContinue | Select-Object Name, Path | Format-Table -AutoSize | Out-Host
Get-SmbShareAccess -Name $SHARE_NAME -ErrorAction SilentlyContinue | Select-Object @{ n = 'AccountName'; e = { ($_.AccountName -split '\\')[-1] } }, AccessRight | Format-Table -AutoSize | Out-Host
if ($ng) { Exit-Script 1 }
Exit-Script 0
