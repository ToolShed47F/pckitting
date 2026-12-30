<#
.SYNOPSIS
    キッティング用: PC名を対話式で変更する。

.DESCRIPTION
    新しいPC名を聞いて、15文字以内・英数字とハイフンだけかを確かめてから変更する。
    Enter だけ、または今と同じ名前なら、何も変えずに次へ進む。
    ドメインに参加しているPCなら、ドメイン管理者の資格情報も聞く。

.EXAMPLE
    .\102-Rename-KittingComputer.ps1

.NOTES
    管理者として開いたPowerShellで実行すること。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

function Exit-Script([int]$Code) {
    exit $Code
}

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    Exit-Script 1
}

Write-Host '=== PC名の変更 ===' -ForegroundColor Cyan

$cs = Get-CimInstance Win32_ComputerSystem
# 再起動待ちの名前があればそれを「今の名前」とする(再起動前にもう一度実行したとき用)
$current = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName').ComputerName
Write-Host "  今のPC名: $current"
if ($cs.PartOfDomain) { Write-Host "  ドメイン: $($cs.Domain)(参加中)" }
else                  { Write-Host '  ドメイン: 参加していない' }

# 1. 新しいPC名
while ($true) {
    $newName = (Read-Host "`n新しいPC名(Enterだけなら変えずに次へ)").Trim()
    if (-not $newName) {
        Write-Host "[SKIP] PC名は変えません($current のまま)" -ForegroundColor Yellow
        Exit-Script $EXIT_SKIP
    }
    if ($newName.Length -gt 15) {
        Write-Host '  15文字以内にしてください(16文字以上だと名前が2つにずれる)。' -ForegroundColor Yellow; continue
    }
    if ($newName -notmatch '^[A-Z0-9-]+$') {
        Write-Host '  英数字とハイフンだけにしてください。' -ForegroundColor Yellow; continue
    }
    if ($newName -match '^\d+$') {
        Write-Host '  数字だけの名前は使えません。' -ForegroundColor Yellow; continue
    }
    if ($newName.StartsWith('-') -or $newName.EndsWith('-')) {
        Write-Host '  先頭と最後にハイフンは使えません。' -ForegroundColor Yellow; continue
    }
    if ($newName -eq $current) {
        Write-Host "[OK] もう $newName になっています。変更は不要です。" -ForegroundColor Green
        Exit-Script $EXIT_OK
    }
    if (Read-KittingYesNo "  $current → $newName に変更します。よろしいですか?") { break }
}

# 2. ドメイン参加PCのときの案内
if ($cs.PartOfDomain) { Write-Host '  ドメイン参加中なので、AD上のコンピューター名も変わります(ドメイン管理者の資格情報が必要)' }

# 3. 変更
try {
    if ($cs.PartOfDomain) {
        Write-Host 'ドメイン管理者のユーザー名とパスワードを入力してください(ユーザー名は「ドメイン名\ユーザー名」の形)。'
        $cred = Get-Credential -Message 'ドメイン管理者の資格情報'
        if (-not $cred) {
            Write-Host '中止しました。何も変更していません。' -ForegroundColor Yellow
            Exit-Script $EXIT_SKIP
        }
        Rename-Computer -NewName $newName -DomainCredential $cred -Force -ErrorAction Stop
    } else {
        Rename-Computer -NewName $newName -Force -ErrorAction Stop
    }
    Write-Host "[OK] PC名を $newName に変更しました(再起動後に反映)" -ForegroundColor Green
} catch {
    Write-Host "[NG] 変更できませんでした: $($_.Exception.Message)" -ForegroundColor Red
    Exit-Script 1
}
Exit-Script $EXIT_RESTART
