# PowerShell で打ったコマンドの履歴(上矢印キーで出てくるもの)を消すコマンド
# 1行目: 今開いている窓の履歴(Get-History で出るもの)を消す
# 2行目: 上矢印キーで出てくる、今開いている窓の履歴を消す
# 3行目: 次に PowerShell を開いたときにも出てくる、保存された履歴のファイルを消す
Clear-History
[Microsoft.PowerShell.PSConsoleReadLine]::ClearHistory()
Remove-Item (Get-PSReadLineOption).HistorySavePath -ErrorAction SilentlyContinue

# トランスクリプトやログの設定(グループポリシー)が入っているか調べるコマンド
# 何も表示されない、または「見つかりません」というエラーだけなら、設定はされていない
Get-ChildItem HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell, HKCU:\SOFTWARE\Policies\Microsoft\Windows\PowerShell -Recurse

# 上と同じことを gpedit.msc(ローカル グループ ポリシー エディター)の画面で見る場所
# コンピューターの構成 → 管理用テンプレート → Windows コンポーネント → Windows PowerShell
#   PowerShell トランスクリプションを開く      … 画面の記録(トランスクリプト)
#   モジュール ログ記録を開始する              … 実行された命令の記録
#   スクリプト ブロックのログ記録を開く         … 実行されたコードの記録
# それぞれ開いて「構成されていません」なら未設定。Windows 11 Home には gpedit 自体が入っていないことがある。

# コマンドプロンプト(cmd)や PowerShell で打ったコマンドの中身が、Windows 全体のイベントログに残る設定かどうか
# 「プロセス作成の監査」と「コマンドラインを含める」設定が両方そろって初めて、打った中身まで残る
# 1つ目: プロセス作成の監査(管理者として実行した PowerShell で)
#   「成功」が出れば、プログラムの起動が記録される設定
auditpol /get /subcategory:"プロセスの作成"

# 2つ目: 起動時のコマンドラインまで含めるかどうか(値が 1 なら含める)
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit" -Name ProcessCreationIncludeCmdLine_Enabled -ErrorAction SilentlyContinue

# 上と同じことを gpedit.msc の画面で見る場所(2か所)
# プロセス作成の監査:
#   コンピューターの構成 → Windows の設定 → セキュリティの設定 → 監査ポリシーの詳細な構成 → 詳細追跡 → プロセス作成の監査
# コマンドラインを含める:
#   コンピューターの構成 → 管理用テンプレート → システム → プロセス作成の監査 → プロセス作成イベントにコマンドラインを含める
# それぞれ「未構成」なら未設定。Home エディションでは gpedit が無いことが多いので、その場合は上のコマンドで確認する。



 
 
 ============================================================
 フォルダ整理 直すところメモ (2026-12-23)
============================================================
対象: GeneralTools リポジトリの 2026-12-23 フォルダ
行番号は今の版のもの。行を足すとずれるので、書いてある順(上から)に直す。


------------------------------------------------------------
 1. ファイルを移す
------------------------------------------------------------
 scripts\     ps1 を全部

 config\      Printers.csv
              RemoveApps.txt
              TrustedSites.txt
              EdgeStartupUrls.txt
              TrayApps.txt
              Office-configuration.xml
              office.txt / eset.txt / serial.txt / reportviewer.txt
              手順の選択.txt
              sample の txt 4つ

 installers\  Office / HPIA / ESET / DocuWorks8 / ReportViewer

 bat は今の場所のまま


------------------------------------------------------------
 2. bat 4本 (5行目)
------------------------------------------------------------
 %~dp0 のすぐ後ろに scripts\ を足す

   前:  %~dp0Run-Kitting.ps1
   後:  %~dp0scripts\Run-Kitting.ps1

 0_流す手順を選ぶ.bat は Select-KittingSteps.ps1 の前に足す


------------------------------------------------------------
 3. ps1: 設定ファイルの読み先 (同じ直し方)
------------------------------------------------------------
   前:  Join-Path $PSScriptRoot 'ファイル名'
   後:  Join-Path (Split-Path $PSScriptRoot) 'config\ファイル名'

   ファイル                          行
   109-Add-Printers.ps1              25
   121-Remove-Apps.ps1               22
   124-Install-Office.ps1            26
   133-Install-ReportViewer.ps1      26
   136-Install-DocuWorks8.ps1        50
   139-Install-ESET.ps1              20
   166-Add-TrustedSites.ps1          23
   169-Set-EdgeStartupPages.ps1      24
   300-Set-TrayIconsAlwaysShow.ps1   93
   Select-KittingSteps.ps1           24


------------------------------------------------------------
 4. ps1: それ以外
------------------------------------------------------------
■ Run-Kitting.ps1

 118行
$logDir = Join-Path (Split-Path $here) 'log'

 182行
$SELECT_FILE = Join-Path (Split-Path $here) 'config\手順の選択.txt'


■ 106-Install-HPDrivers.ps1

 67行
    (Join-Path (Split-Path $PSScriptRoot) 'installers\HPIA\HPImageAssistant.exe'),


■ 124-Install-Office.ps1

 39行
    if (-not [IO.Path]::IsPathRooted($v)) { $v = Join-Path (Split-Path $PSScriptRoot) $v }


■ 133-Install-ReportViewer.ps1

 82行の下に1行追加
    if (-not [IO.Path]::IsPathRooted($path)) { $path = Join-Path (Split-Path $PSScriptRoot) $path }

 27行
$LOG_DIR = Join-Path (Split-Path $PSScriptRoot) 'log'


■ 136-Install-DocuWorks8.ps1

 63行の下に1行追加
if ($SourcePath -and -not [IO.Path]::IsPathRooted($SourcePath)) { $SourcePath = Join-Path (Split-Path $PSScriptRoot) $SourcePath }


■ 139-Install-ESET.ps1

 72行
if (-not [IO.Path]::IsPathRooted($installer)) { $installer = Join-Path (Split-Path $PSScriptRoot) $installer }

 19行
$LOG_PATH = Join-Path (Split-Path $PSScriptRoot) 'log\eset_install.log'


■ Template-ManualStep.ps1

 82行
        $local = Join-Path (Split-Path $PSScriptRoot) $target


■ Compare-KittingFolders.ps1

 26行
    [string]$New = (Split-Path $PSScriptRoot),


------------------------------------------------------------
 5. 設定ファイルの中身
------------------------------------------------------------
■ office.txt
SetupPath=installers\Office\setup.exe
ConfigPath=config\Office-configuration.xml

■ eset.txt
InstallerPath=installers\ESET\ees_nt64.msi

■ serial.txt
SourcePath=installers\DocuWorks8

■ reportviewer.txt
installers\ReportViewer\ReportViewer.msi
(SQLSysClrTypes.msi を使うときは、この行より上に書く)

 共有フォルダーから入れているものは、今のままでよい


------------------------------------------------------------
 6. .gitignore に追加
------------------------------------------------------------
installers/
log/

# 使い方: .\upload.ps1 ファイル名 [ファイル名2 ...]
param([Parameter(Mandatory, ValueFromRemainingArguments)][string[]]$Path)

# 自分のWorkerのアドレスに書き換える(最後の / は付けない)
$Url = "https://memo..workers.dev"
if ($env:MEMO_URL) { $Url = $env:MEMO_URL }

function Read-Secret($label) {
    $s = Read-Host $label -AsSecureString
    [System.Net.NetworkCredential]::new('', $s).Password
}
$pin = if ($env:MEMO_PIN) { $env:MEMO_PIN } else { Read-Secret "合言葉(PIN)" }
$pass = if ($env:MEMO_KEY) { $env:MEMO_KEY } else { Read-Secret "暗号の合言葉(ENC_KEY)" }

$utf8 = [System.Text.Encoding]::UTF8
$kdf = [System.Security.Cryptography.Rfc2898DeriveBytes]::new(
    $utf8.GetBytes($pass), $utf8.GetBytes("memo-relay-v1"), 20000,
    [System.Security.Cryptography.HashAlgorithmName]::SHA256)
$keys = $kdf.GetBytes(64)

function ConvertTo-Hex([byte[]]$b) { -join ($b | ForEach-Object { $_.ToString("x2") }) }

$check = ConvertTo-Hex ([System.Security.Cryptography.Rfc2898DeriveBytes]::new(
    $utf8.GetBytes($pass), $utf8.GetBytes("memo-relay-check-v1"), 200000,
    [System.Security.Cryptography.HashAlgorithmName]::SHA256).GetBytes(32))

function Get-NameTag([string]$n) {
    $h = [System.Security.Cryptography.HMACSHA256]::new([byte[]]$keys[32..63])
    ConvertTo-Hex $h.ComputeHash($utf8.GetBytes("name:$n"))
}

function Protect-Text([string]$plain) {
    $aes = [System.Security.Cryptography.Aes]::Create()
    $aes.Key = [byte[]]$keys[0..31]
    $aes.GenerateIV()
    $bytes = $utf8.GetBytes($plain)
    $ct = $aes.CreateEncryptor().TransformFinalBlock($bytes, 0, $bytes.Length)
    $data = [byte[]]($aes.IV + $ct)
    $hmac = [System.Security.Cryptography.HMACSHA256]::new([byte[]]$keys[32..63])
    "MEMO1:" + [Convert]::ToBase64String([byte[]]($data + $hmac.ComputeHash($data)))
}

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

foreach ($p in $Path) {
    try {
        $file = Get-Item -LiteralPath $p -ErrorAction Stop
        $box = Protect-Text ([System.IO.File]::ReadAllText($file.FullName))
        $name = Protect-Text $file.Name
        $b = [guid]::NewGuid().ToString("N")
        $tag = Get-NameTag $file.Name
        $body = "--$b`r`nContent-Disposition: form-data; name=`"file`"; filename=`"enc.txt`"`r`nContent-Type: text/plain`r`n`r`n$box`r`n" +
                "--$b`r`nContent-Disposition: form-data; name=`"name`"`r`n`r`n$name`r`n" +
                "--$b`r`nContent-Disposition: form-data; name=`"tag`"`r`n`r`n$tag`r`n--$b--`r`n"
        Invoke-RestMethod -Uri "$Url/file" -Method Post -Headers @{ "X-PIN" = $pin; "X-CHECK" = $check } `
            -ContentType "multipart/form-data; boundary=$b" -Body $body | Out-Null
        Write-Host "アップロードしました: $($file.Name)"
    } catch {
        Write-Host "失敗: $p  $($_.Exception.Message) $($_.ErrorDetails.Message)"
    }
}

# 使い方: .\download.ps1  (今いるフォルダの download に保存)

# 自分のWorkerのアドレスに書き換える(最後の / は付けない)
$Url = "https://memo..workers.dev"
if ($env:MEMO_URL) { $Url = $env:MEMO_URL }

function Read-Secret($label) {
    $s = Read-Host $label -AsSecureString
    [System.Net.NetworkCredential]::new('', $s).Password
}
$pin = if ($env:MEMO_PIN) { $env:MEMO_PIN } else { Read-Secret "合言葉(PIN)" }
$pass = if ($env:MEMO_KEY) { $env:MEMO_KEY } else { Read-Secret "暗号の合言葉(ENC_KEY)" }

$utf8 = [System.Text.Encoding]::UTF8
$kdf = [System.Security.Cryptography.Rfc2898DeriveBytes]::new(
    $utf8.GetBytes($pass), $utf8.GetBytes("memo-relay-v1"), 20000,
    [System.Security.Cryptography.HashAlgorithmName]::SHA256)
$keys = $kdf.GetBytes(64)

function Unprotect-Text([string]$box) {
    $raw = [Convert]::FromBase64String($box.Trim().Substring(6))
    $data = [byte[]]$raw[0..($raw.Length - 33)]
    $hmac = [System.Security.Cryptography.HMACSHA256]::new([byte[]]$keys[32..63])
    $tag = [Convert]::ToBase64String($hmac.ComputeHash($data))
    if ($tag -ne [Convert]::ToBase64String([byte[]]$raw[($raw.Length - 32)..($raw.Length - 1)])) {
        throw "復号できません。暗号の合言葉を確認してください"
    }
    $aes = [System.Security.Cryptography.Aes]::Create()
    $aes.Key = [byte[]]$keys[0..31]
    $aes.IV = [byte[]]$data[0..15]
    $utf8.GetString($aes.CreateDecryptor().TransformFinalBlock($data, 16, $data.Length - 16))
}

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

function Get-Box($path) {
    (Invoke-WebRequest -UseBasicParsing -Uri "$Url$path" -Headers @{ "X-PIN" = $pin }).Content
}

# 同じ名前があれば (2) (3) を付けて、上書きしない
function Save-Text($name, $content) {
    $name = $name -replace '[\\/:*?"<>|]', '_'
    $base = [IO.Path]::GetFileNameWithoutExtension($name)
    $ext = [IO.Path]::GetExtension($name)
    $to = Join-Path $dir $name
    $n = 2
    while (Test-Path -LiteralPath $to) { $to = Join-Path $dir "$base ($n)$ext"; $n++ }
    [IO.File]::WriteAllText($to, $content, [Text.UTF8Encoding]::new($true))
    Write-Host "保存しました: $to"
}

# 暗号化されていれば復号し、以前の平文データはそのまま返す
function Open-Data([string]$s) {
    if ($s.StartsWith("MEMO1:")) { Unprotect-Text $s } else { $s }
}

try {
    $dir = Join-Path (Get-Location).Path "download"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $memos = Get-Box "/memo" | ConvertFrom-Json
    $items = foreach ($m in $memos) { "[$($m.time)]`n$(Open-Data $m.data)" }
    if ($items) { Save-Text "memo.txt" ($items -join "`n`n") }

    $list = Get-Box "/files" | ConvertFrom-Json
    foreach ($f in $list) {
        Save-Text (Open-Data $f.name) (Open-Data (Get-Box "/file?id=$($f.id)"))
    }
    Write-Host "完了"
} catch {
    Write-Host "失敗: $($_.Exception.Message)"
}

