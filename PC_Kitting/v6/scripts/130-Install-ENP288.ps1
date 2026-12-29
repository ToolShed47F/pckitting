<#
.SYNOPSIS
    キッティング用(手作業): ENP288のインストール
.DESCRIPTION
    画面を開くところまでを自動で行い、そのあとは担当者が操作する。項目の意味は Kitting-Common.ps1 の Invoke-ManualStep を参照。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$step = @{
    Title     = 'ENP288のインストール'
    Open      = '..\installers\ENP288\ENP288Setup.exe'
    CheckName = 'EasyMP Network Projection'
    Guide     = @'
画面の案内どおりに進めてください。
終わったら(インストーラーの画面が閉じたら)、このターミナルに戻って Enter を押してください。
'@
}
exit (Invoke-ManualStep @step)
