# テンプレートの作り直し方

3つのテンプレートのもとになるファイルです。使うだけなら、このフォルダは要りません。

## 直し方

1. このフォルダのファイルを直す
2. `build.bat` をダブルクリックする
3. 各フォルダのHTMLが新しくなる(1つのファイルだけで動く)

各フォルダのHTMLを直接直すと、次に `build.bat` を実行したときに元へ戻ります。

| 直すファイル | できるHTML |
|---|---|
| `pc-setup-template.html` | `ManualTemplate/pc-setup-template.html` |
| `proposal-template.html` | `ProposalTemplate/proposal-template.html` |
| `task-board.html` | `TaskBoard/task-board.html` |

## 共通部品(common)

`@include common/名前` だけの行が、そのファイルの中身に置き換わります。

| ファイル | 中身 | 使うテンプレート |
|---|---|---|
| `text.js` | 文字の変換、URLの終わりの判定、テキストの読み込み | 3つ全部 |
| `start.js` | 起動、コピーボタン、画像の拡大と軽量化 | 手順書・提案書 |
| `markdown.js` | テキストの書き方を読んでHTMLにする | 手順書・提案書 |
| `editor.js` | 編集、下書き、元に戻す、描き込み、保存 | 手順書・提案書 |
| `editor.css` / `editor.html` | 編集の画面 | 手順書・提案書 |
| `doc-image.css` / `doc-copy.css` | 画像とコピーボタンの見た目 | 手順書・提案書 |
