<#
.SYNOPSIS
    キッティング用: 初回起動時に作った作業用ユーザー(設定ユーザー)と、そのユーザーフォルダーを削除する。

.DESCRIPTION
    1. 削除できるユーザーだけを番号で表示する
       (組み込みユーザー、今サインインしているユーザー、実行中の管理者は出さない)
    2. 選んだユーザー名を、もう一度入力してもらう(選び間違いを防ぐため)
    3. ユーザーフォルダー → ユーザー の順に削除する
       (この順なら、途中で失敗してもユーザーが残るので、もう一度実行できる)

.NOTES
    管理者として実行すること。削除したユーザーフォルダーの中身は元に戻せない。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$SID_ADMINISTRATORS = 'S-1-5-32-544'
$BUILT_IN = '-(500|501|503|504)$'   # Administrator、Guest など、Windows に最初からあるユーザー

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    exit $EXIT_NG
}

Write-Host '=== 作業用ユーザーの削除 ===' -ForegroundColor Cyan

# 1. 削除できるユーザーを集める
$mySid    = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$screenUser = "$((Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue).UserName)".Split('\')[-1]
Write-Host "  画面にログオンしているユーザー  : $(if ($screenUser) { $screenUser } else { '不明' })"
Write-Host "  このスクリプトを動かすユーザー  : $env:USERNAME`n"
try {
    $profiles = @(Get-CimInstance Win32_UserProfile -ErrorAction Stop)
} catch {
    Write-Host "[NG] ログオン中かどうかを確かめられないので、削除しません: $($_.Exception.Message)" -ForegroundColor Red
    exit $EXIT_NG
}
$list = @()
foreach ($u in (Get-LocalUser | Where-Object { $_.SID.Value -notmatch $BUILT_IN } | Sort-Object Name)) {
    $prof = $profiles | Where-Object SID -eq $u.SID.Value | Select-Object -First 1
    if ($u.SID.Value -eq $mySid -or $u.Name -eq $screenUser -or ($prof -and $prof.Loaded)) {
        Write-Host "  (対象外) $($u.Name) … サインイン中、または実行中のユーザー" -ForegroundColor DarkGray
        continue
    }
    $list += [pscustomobject]@{ Name = $u.Name; Sid = $u.SID.Value; Profile = $prof; Path = $(if ($prof) { $prof.LocalPath } else { 'フォルダーなし' }) }
}
if ($list.Count -eq 0) {
    Write-Host '削除できるユーザーがいません。作業用ユーザーがサインインしたままなら、PCを再起動してから実行してください。' -ForegroundColor Yellow
    exit $EXIT_SKIP
}

# 2. 選んでもらう
Write-Host "`n--- 削除できるユーザー ---"
for ($i = 0; $i -lt $list.Count; $i++) { Write-Host ('  {0}: {1}  ({2})' -f ($i + 1), $list[$i].Name, $list[$i].Path) }
$target = Select-KittingUser '削除する作業用ユーザーの番号か名前(Enterだけで中止)' $list
if (-not $target) { Write-Host '中止しました。何も変更していません。' -ForegroundColor Yellow; exit $EXIT_SKIP }

# 3. 削除してよいか確かめる
# 3-a. このスクリプト自身が、消すフォルダーの中に置かれていないか
if ($target.Profile -and "$PSScriptRoot\".StartsWith($target.Path + '\', [StringComparison]::OrdinalIgnoreCase)) {
    Write-Host "[NG] キッティングのフォルダーが $($target.Path) の中にあります。C:\Kitting などへ移してから実行してください。" -ForegroundColor Red
    exit $EXIT_NG
}
# 3-b. 使える管理者がいなくならないか
try {
    $admins = @(Get-LocalGroupMember -SID $SID_ADMINISTRATORS -ErrorAction Stop | Where-Object {
        $a = Get-LocalUser -SID $_.SID -ErrorAction SilentlyContinue
        $a -and $a.Enabled -and $a.SID.Value -ne $target.Sid -and $a.SID.Value -notmatch '-500$'
    })
} catch {
    Write-Host "[NG] 管理者の一覧を調べられませんでした: $($_.Exception.Message)" -ForegroundColor Red
    exit $EXIT_NG
}
if ($admins.Count -eq 0) {
    Write-Host "[NG] $($target.Name) を消すと、使える管理者がいなくなります。先に管理者ユーザーを作ってください。" -ForegroundColor Red
    exit $EXIT_NG
}

Write-Host "`n--- この内容で削除します(元に戻せません) ---" -ForegroundColor Cyan
Write-Host "  ユーザー          : $($target.Name)"
Write-Host "  ユーザーフォルダー: $($target.Path)"
if ((Read-Host '削除するユーザー名をもう一度入力してください(違う名前なら中止)').Trim() -ne $target.Name) {
    Write-Host '中止しました。何も変更していません。' -ForegroundColor Yellow
    exit $EXIT_SKIP
}

# 4. 削除する(フォルダー → ユーザーの順)
try {
    if ($target.Profile) {
        $target.Profile | Remove-CimInstance -ErrorAction Stop
        Write-Host "[OK] ユーザーフォルダー $($target.Path) を削除しました" -ForegroundColor Green
    }
    Remove-LocalUser -SID $target.Sid -ErrorAction Stop
    Write-Host "[OK] ユーザー $($target.Name) を削除しました" -ForegroundColor Green
} catch {
    Write-Host "[NG] 削除できませんでした: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host '     PCを再起動してから、この手順をもう一度実行してください。' -ForegroundColor Red
    exit $EXIT_NG
}
exit $EXIT_OK
