<#
.SYNOPSIS
    キッティング用(手作業): コワークストレージドライブのインストール
.DESCRIPTION
    画面を開くところまでを自動で行い、そのあとは担当者が操作する。項目の意味は Kitting-Common.ps1 の Invoke-ManualStep を参照。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$step = @{
    Title     = 'コワークストレージドライブのインストール'
    Open      = '..\installers\CoworkStorage\コワークストレージドライブ 1.0.22677 (x64-ja).msi'
    Guide     = @'
画面の案内どおりにインストールしてください。
再起動を求められても、まだ再起動しないでください(最後にまとめて行います)。
終わったら(インストーラーの画面が閉じたら)、このターミナルに戻って Enter を押してください。
'@
}
exit (Invoke-ManualStep @step)
