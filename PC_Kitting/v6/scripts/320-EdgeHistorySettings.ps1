<#
.SYNOPSIS
    キッティング用(手作業): Edgeの履歴削除設定の変更
.DESCRIPTION
    画面を開くところまでを自動で行い、そのあとは担当者が操作する。項目の意味は Kitting-Common.ps1 の Invoke-ManualStep を参照。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$step = @{
    Title     = 'Edgeの履歴削除設定の変更'
    Open      = 'msedge.exe'
    Guide     = @'
Microsoft Edgeが開きます。

1. アドレスバーに以下を入力してEnterを押してください。
   edge://settings/clearBrowserData

2. 削除するデータの種類と期間を選択してください。
3. 必要な操作を行ってください。

終わったら、このターミナルに戻ってEnterを押してください。
'@
}
exit (Invoke-ManualStep @step)
