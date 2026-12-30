<#
.SYNOPSIS
    キッティング用(手作業): 2. DocuWorks 8 アップデート
.DESCRIPTION
    画面を開くところまでを自動で行い、そのあとは担当者が操作する。項目の意味は Kitting-Common.ps1 の Invoke-ManualStep を参照。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$step = @{
    Title     = '2. DocuWorks 8 アップデート'
    Open      = '..\installers\DocuWorks8\other\02_アップデート8_0_15\64bit\Setup.exe'
    Guide     = @'
画面の案内どおりに進めてください。
終わったら(インストーラーの画面が閉じたら)、このターミナルに戻って Enter を押してください。
'@
}
exit (Invoke-ManualStep @step)
