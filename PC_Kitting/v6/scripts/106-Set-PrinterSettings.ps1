<#
.SYNOPSIS
    キッティング用(手作業): プリンターの情報取得を有効にする
.DESCRIPTION
    画面を開くところまでを自動で行い、そのあとは担当者が操作する。項目の意味は Kitting-Common.ps1 の Invoke-ManualStep を参照。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$step = @{
    Title     = 'プリンターの情報取得を有効にする'
    Open      = 'ms-settings:printers'
    Guide     = @'
プリンター一覧の画面が開きます。
追加したプリンターを選んでプリンターのプロパティ→プリンターの構成タブから
プリンター本体の情報を取得をクリック。（追加したプリンターすべてについておこなう）
ついでに、下記のものがプリンター一覧にあればデバイス削除しておく。
・MS XPS Document Writer
・OneNote
・Send to One Note
終わったら(インストーラーの画面が閉じたら)、このターミナルに戻って Enter を押してください。
'@
}
exit (Invoke-ManualStep @step)
