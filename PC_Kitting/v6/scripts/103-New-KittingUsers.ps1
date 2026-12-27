<#
.SYNOPSIS
    キッティング用: ローカルの管理者ユーザーと使用者ユーザーを対話式で作成する。

.DESCRIPTION
    実行すると、ユーザー名・フルネーム・パスワードを順番に聞く。
    パスワードは2回入力し、一致しなければ聞き直す。
    管理者ユーザーも使用者ユーザーも、パスワードは無期限にする。
    最後に内容を表示し、Y を押したときだけ作成する。
    管理者と使用者は、Enter だけで片方ずつとばせる(途中で失敗して、もう一度実行するとき用)。
    1つでも失敗したら、終了コード 1 で終わる。

.EXAMPLE
    .\103-New-KittingUsers.ps1

.NOTES
    管理者として開いたPowerShellで実行すること。
    作業用ユーザーの削除は 210-Remove-SetupUser.ps1 で別に行う。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

# グループはSIDで指定(OSの言語に関係なく動く)
$SID_ADMINISTRATORS = 'S-1-5-32-544'
$SID_USERS          = 'S-1-5-32-545'

function Exit-Script([int]$Code) {
    exit $Code
}

# 管理者として実行されているか確認
if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    Exit-Script 1
}

function Read-UserName([string]$Label) {
    while ($true) {
        $name = (Read-Host "$Label のユーザー名(ログオン名。作成済みなら Enter だけでとばす)").Trim()
        if (-not $name) { return '' }
        if ($name.Length -gt 20) {
            Write-Host '  20文字以内にしてください。' -ForegroundColor Yellow
            continue
        }
        if ($name -match '["/\\\[\]:;|=,+*?<>@]') {
            Write-Host '  次の記号は使えません: " / \ [ ] : ; | = , + * ? < > @' -ForegroundColor Yellow
            continue
        }
        if (Get-LocalUser -Name $name -ErrorAction SilentlyContinue) {
            Write-Host "  $name は既にこのPCにいます。別の名前にするか、Enter だけでとばしてください。" -ForegroundColor Yellow
            continue
        }
        return $name
    }
}

function ConvertTo-PlainText([Security.SecureString]$Secure) {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

function Read-Password([string]$Name, [switch]$Required) {
    while ($true) {
        $pw1 = Read-Host "$Name のパスワード" -AsSecureString
        $pw2 = Read-Host "$Name のパスワード(確認のためもう一度)" -AsSecureString
        if ((ConvertTo-PlainText $pw1) -cne (ConvertTo-PlainText $pw2)) {
            Write-Host '  パスワードが一致しません。もう一度入力してください。' -ForegroundColor Yellow
            continue
        }
        if ($pw1.Length -eq 0) {
            if ($Required) {
                Write-Host '  管理者のパスワードは空にできません。' -ForegroundColor Yellow
                continue
            }
            Write-Host '  パスワードが空のユーザーでは、複合機から scan フォルダーに保存できません。' -ForegroundColor Yellow
            if (-not (Read-KittingYesNo '  空のままでいいですか?')) { continue }
        }
        return $pw1
    }
}

# 1人分を作る。全部うまくいったら $true を返す
function New-KittingUser($Info) {
    $ok = $true
    try {
        $params = @{ Name = $Info.Name; FullName = $Info.FullName; ErrorAction = 'Stop' }
        if ($Info.Password.Length -eq 0) { $params.NoPassword = $true }
        else { $params.Password = $Info.Password }
        New-LocalUser @params | Out-Null
    } catch {
        Write-Host "[NG] $($Info.Name) を作成できませんでした: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
    # パスワードを無期限にする(-NoPassword と -PasswordNeverExpires は New-LocalUser で一緒に使えないので、作ったあとで設定する)
    try {
        Set-LocalUser -Name $Info.Name -PasswordNeverExpires $true -ErrorAction Stop
    } catch {
        Write-Host "[NG] $($Info.Name) のパスワードを無期限にできませんでした: $($_.Exception.Message)" -ForegroundColor Red
        $ok = $false
    }
    try {
        Add-LocalGroupMember -SID $Info.GroupSid -Member $Info.Name -ErrorAction Stop
        Write-Host "[OK] $($Info.Name) を作成しました($($Info.Label))" -ForegroundColor Green
    } catch {
        Write-Host "[NG] $($Info.Name) は作成しましたが、グループに追加できませんでした: $($_.Exception.Message)" -ForegroundColor Red
        $ok = $false
    }
    return $ok
}

Write-Host '=== ローカルユーザーの作成 ===' -ForegroundColor Cyan

$users = @()

# 1. 管理者ユーザー
Write-Host "`n--- 管理者ユーザー(Administrators、パスワード無期限) ---"
$adminName = Read-UserName '管理者'
if ($adminName) {
    $adminFull = Read-Host '管理者 のフルネーム(Enterで「管理者」)'
    if (-not $adminFull) { $adminFull = '管理者' }
    $adminPw = Read-Password $adminName -Required
    $users += @{ Label = '管理者'; Name = $adminName; FullName = $adminFull; Password = $adminPw; GroupSid = $SID_ADMINISTRATORS }
}

# 2. 使用者ユーザー
Write-Host "`n--- 使用者ユーザー(標準ユーザー、パスワード無期限) ---"
while ($true) {
    $userName = Read-UserName '使用者'
    if (-not $userName -or $userName -ne $adminName) { break }
    Write-Host '  管理者と同じ名前にはできません。' -ForegroundColor Yellow
}
if ($userName) {
    $userFull = Read-Host '使用者 のフルネーム(Enterで省略)'
    $userPw = Read-Password $userName
    $users += @{ Label = '使用者'; Name = $userName; FullName = $userFull; Password = $userPw; GroupSid = $SID_USERS }
}

if ($users.Count -eq 0) {
    Write-Host '[SKIP] ユーザーは作成しませんでした' -ForegroundColor Yellow
    Exit-Script $EXIT_SKIP
}

# 3. 確認
Write-Host "`n--- この内容で作成します ---" -ForegroundColor Cyan
foreach ($u in $users) {
    $pwText = if ($u.Password.Length -eq 0) { '空' } else { '設定あり' }
    Write-Host ("  {0}: {1}  フルネーム: {2}  パスワード: {3}" -f $u.Label, $u.Name, $u.FullName, $pwText)
}

if (-not (Read-KittingYesNo '作成しますか?')) {
    Write-Host '中止しました。何も作成していません。' -ForegroundColor Yellow
    Exit-Script $EXIT_SKIP
}

# 4. 作成
Write-Host ''
$ng = $false
foreach ($u in $users) {
    if (-not (New-KittingUser $u)) { $ng = $true; continue }
    if ($u.Label -eq '使用者') {
        # 200(scan フォルダー)が、この人を自動で選べるように覚えておく
        try { Save-KittingMainUser $u.Name }
        catch { Write-Host "[注意] 使用者を記録できませんでした。200 では一覧から選んでください: $($_.Exception.Message)" -ForegroundColor Yellow }
    }
}

# 5. 結果
Write-Host "`n--- ローカルユーザー ---"
Get-LocalUser | Format-Table Name, FullName, Enabled, PasswordExpires -AutoSize | Out-Host
Write-Host '--- Administrators グループ ---'
Get-LocalGroupMember -SID $SID_ADMINISTRATORS | Format-Table Name, PrincipalSource -AutoSize | Out-Host

if ($ng) { Exit-Script $EXIT_NG }
Exit-Script $EXIT_OK
