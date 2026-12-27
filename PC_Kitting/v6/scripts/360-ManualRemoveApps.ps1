<#
.SYNOPSIS
    キッティング用(手作業): HP関連のアンインストール
.DESCRIPTION
    画面を開くところまでを自動で行い、そのあとは担当者が操作する。項目の意味は Kitting-Common.ps1 の Invoke-ManualStep を参照。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$step = @{
    Title     = 'HP関連のアンインストール'
    Open      = 'ms-settings:appsfeatures'
    Guide     = @'
「インストールされているアプリ」の一覧が開きます。
下記に記載されているアプリを選んで「・・・」からアンインストールを選択してください。
- アンインストールするアプリ（上から順に）
HP Wolf Security
HP Wolf Security Console
HP Security Update Service
Xbox
Xbox Live
途中で再起動がかかったら、同じユーザーでログオンし直し、
設定の「インストールされているアプリ」から残りを消してください(一覧は README の 8 にもあります)。
作業が終わったら、このターミナルに戻って
Enter を押してください。
'@
}
exit (Invoke-ManualStep @step)
