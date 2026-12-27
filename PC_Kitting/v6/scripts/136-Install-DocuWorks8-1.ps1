<#
.SYNOPSIS
    キッティング用(手作業): 1. DocuWorks 8 本体・ネットプリント
.DESCRIPTION
    画面を開くところまでを自動で行い、そのあとは担当者が操作する。項目の意味は Kitting-Common.ps1 の Invoke-ManualStep を参照。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$step = @{
    Title     = '1. DocuWorks 8 本体・ネットプリント'
    Open      = '..\installers\DocuWorks8\autorun\Autorun.exe'
    CheckName = 'DocuWorks'
    Guide     = @'
最初にDocuWorks8本体をインストールします。
画面がでたら日本語を選択して、DocuWorks8のインストールを選択。
終わったら(インストーラーの画面が閉じたら)、このターミナルに戻って Enter を押してください。
'@
}
exit (Invoke-ManualStep @step)
