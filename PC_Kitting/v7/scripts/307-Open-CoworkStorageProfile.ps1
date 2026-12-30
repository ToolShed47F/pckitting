<#
.SYNOPSIS
    キッティング用(手作業): コワークストレージのプロファイルを開く
.DESCRIPTION
    画面を開くところまでを自動で行い、そのあとは担当者が操作する。項目の意味は Kitting-Common.ps1 の Invoke-ManualStep を参照。
    205 でコワークストレージドライブを入れてから流す(入っていないと、プロファイルを開くアプリが無い)。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$step = @{
    Title     = 'コワークストレージのプロファイル'
    Open      = '..\installers\CoworkStorage\一般ユーザー用 (コワークストレージ).ff-profile'
    Guide     = @'
コワークストレージの画面が開いたら、案内どおりに進めてください。
終わったら、このターミナルに戻って Enter を押してください。
'@
}
exit (Invoke-ManualStep @step)
