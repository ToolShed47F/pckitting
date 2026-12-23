# PowerShell で打ったコマンドの履歴(上矢印キーで出てくるもの)を消すコマンド
# 1行目: 今開いている窓の履歴(Get-History で出るもの)を消す
# 2行目: 上矢印キーで出てくる、今開いている窓の履歴を消す
# 3行目: 次に PowerShell を開いたときにも出てくる、保存された履歴のファイルを消す
Clear-History
[Microsoft.PowerShell.PSConsoleReadLine]::ClearHistory()
Remove-Item (Get-PSReadLineOption).HistorySavePath -ErrorAction SilentlyContinue



 
 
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
