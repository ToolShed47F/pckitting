<#
.SYNOPSIS
    キッティング用(手作業): Windows Update
.DESCRIPTION
    画面を開くところまでを自動で行い、そのあとは担当者が操作する。項目の意味は Kitting-Common.ps1 の Invoke-ManualStep を参照。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$step = @{
    Title     = 'Windows Update'
    Open      = 'ms-settings:windowsupdate'
    Guide     = @'
Windows Updateの画面で「更新プログラムのチェック」を押してください。

表示された更新プログラムを確認し、必要なものをインストールしてください。

※ 26H2などの機能更新プログラムは、必要がなければインストールしないでください。

再起動を求められても、まだ再起動しないでください(このあと、続けるか、区切って再起動するかを選べます)。

更新が完了したら(「再起動が必要」と出たときも)、このターミナルに戻って Enter を押してください。
'@
}
exit (Invoke-ManualStep @step)
