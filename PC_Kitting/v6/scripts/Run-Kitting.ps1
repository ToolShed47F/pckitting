<#
.SYNOPSIS
    キッティング親スクリプト。先頭に番号の付いた *.ps1 を、段ごとに、下の $Run に書いた番号順に実行する。

.DESCRIPTION
    番号で段が決まる。流すときに、どの段を流すかを選ぶ。
      第1段(番号 100~199)… 使用者ユーザーが初めてログオンする前に、管理者で流す
      第2段(番号 200~299)… 使用者ユーザーで一度ログオンしたあとに、管理者で流す
      第3段(番号 300~)    … 使用者ユーザーでログオンして、そのユーザーで流す(管理者でなくてよい)
    - 同じフォルダにある「先頭が数字の *.ps1」を 番号→ファイル で対応付ける。
    - 実行するステップは下の $Run に「番号」で並べる。順番は書いた順。
    - やらないステップは「0_流す手順を選ぶ.bat」で、上下キーとスペースでオフにできる(手順の選択.txt に残る)。
      行頭に # を付けてコメントアウトしても除外できる。
    - ログは log フォルダに2つ残す。
        kitting_段_PC名_日時.log       … 手順ごとの成否のまとめ
        kitting_段_PC名_日時_詳細.log  … 画面に出た内容の全部(失敗の原因はこちらを見る)
    - 既定は失敗しても続行。
    - 各スクリプトの終了コード: 0=成功 / 1=失敗 / 2=とばした / 3010=成功(再起動が必要) / 3011=成功(サインアウトする)

.EXAMPLE
    .\Run-Kitting.ps1 -Phase 1     # 第1段
    .\Run-Kitting.ps1 -Phase 1 -To 100     # 第1段のうち、管理者を作ってサインアウトするまで(1_ の .bat)
    .\Run-Kitting.ps1 -Phase 1 -From 101   # 第1段の残り(2_ の .bat)
    .\Run-Kitting.ps1              # どの段を流すか聞いてくる
    .\Run-Kitting.ps1 -Phase 1 -StopOnError   # 失敗したら止める

.NOTES
    ふだんは同じフォルダの「1_設定ユーザーで実行.bat」などをダブルクリックして使う(管理者が要る段は自動で管理者に切り替わる)。
#>
param(
    [ValidateSet(0, 1, 2, 3)]
    [int]$Phase = 0,       # 流す段(0 なら聞く)
    [int]$From = 0,        # この番号から流す(0 なら段の最初から)
    [int]$To = 0,          # この番号まで流す(0 なら段の最後まで)
    [switch]$StopOnError   # 付けると、失敗した時点で止める(既定は続行)
)

# ───────────────────────────────────────────────
# 実行するステップ(番号)。この順に実行する。
# やらないものは「0_流す手順を選ぶ.bat」でオフにする(手順の選択.txt に残る)。行頭に # を付けて除外してもよい。
# ───────────────────────────────────────────────
$Run = @(
    # --- 第1段(100~199): 管理者で実行(使用者ユーザーが初めてログオンする前) ---
    # ▼ 入力や画面の操作が要るもの(134 が終われば、あとは最後まで放っておける)
    100   # 管理者ユーザーを作る(作ったらサインアウト)
    101   # 使用者ユーザーを作る
    102   # PC名を変える(再起動は全部終わってから)
    103   # その他の Microsoft 製品の更新も受け取るをオンにする
    104   # Windows Updateを実行する
    105   # フォントを追加する
    106   # プリンターを追加する
    107   # プリンター情報を取得するをクリック
    108   # 社内のネットワークをプライベートにする
    110   # ファイルとプリンターの共有をオンにする
    112   # アプリのアンインストール（一部）RemoveApps.txtに書いたもの
    114   # Officeのインストール
    116   # Adobe Acrobat Readerのインストール
    118   # PDF の既定のアプリを Adobe にする
    120   # Report Viewerのインストール
    122   # DocuWorks 8のインストール
    124   # DocuWorks 8 アップデート
    126   # DocuWorks 8 オプション
    128   # スキャナーのNSU3をインストールする
    130   # ENP288をインストールする プロジェクター関係
#   132   # TEPRA_SR5900Pのドライバーをインストールする
    134   # ESETのインストール(アプリ類の最後)
    # ▼ ここから下は自動で進む
    150   # SMB1 のサーバー機能を有効にする
    154   # ディスプレイの拡大率を 100% にする
    156   # 通常使うプリンターを DocuWorks Printer にする
    158   # プリンターの既定を白黒・片面にする
    160   # 初回ログオンのプライバシー設定を出さない（オフで固定）
    162   # スリープを「なし」にする
    164   # 画面のタイムアウトを「なし」にする
    166   # ふたを閉じたときに何もしない(ノートPC)
    168   # 音量をミュートにする
    172   # 信頼済みサイトをインターネットオプションに追加する
    174   # Edge の起動時のページをGoogleにする
    176   # タスクバーのピン留めを外す（一部）
#   178   # タスクバーの検索欄を非表示にする
#   180   # スタートメニューを一覧表示にする
    182   # スタートメニューのモバイルデバイスをオフにする
    184   # スクリーンセーバーを15分のブランク設定

    # --- 第2段(200~299): 使用者ユーザーで一度ログオンしたあと、管理者で実行 ---
    200   # scan フォルダーを作って共有する(使用者のユーザーフォルダーができてから)
    205   # コワークストレージドライブのインストール
    210   # 作業用ユーザー(Settei)を削除する

    # --- 第3段(300~399): 使用者ユーザーでログオンして、そのユーザーで実行(管理者でなくてよい) ---
    # ▼ 画面の操作や確認が要るもの
    300   # DocuWorks 8を起動してリンク設定をする
    305   # EasyMPを起動して接続モードの既定を設定する
    307   # コワークストレージのプロファイルを開く
    310   # HPサポートアシスタントを起動して、更新をかける
    320   # Edgeの履歴で削除するデータの選択
    325   # ダウンロードフォルダーの中身を消す(Y/Nの確認あり)
    # ▼ 自動で進む
    340   # トレイのアイコンを常に表示(アプリを一度起動して、トレイに出てから)
    345   # エクスプローラーで拡張子を表示する
    350   # クイックアクセスの履歴を消す
    355   # ゴミ箱を空にする
    # ▼ 最後の手作業(再起動がかかるので必ず最後)
    360   # 手動でいらないアプリをアンインストール HP Wolf Securityで再起動が強制される
)
# ───────────────────────────────────────────────

# 途中で再起動がかかる手順。流す直前に、そこまでの結果の一覧を出す
$REBOOT_STEPS = @(360)
# 終わったあとに、続けるか区切るかを聞く手順。区切ると、次に同じ .bat を流したときに続きから始められる
$PAUSE_STEPS = @(104)

. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

$PHASES = @{
    1 = @{ Min = 100; Max = 199;          Admin = $true;  Label = '第1段: 使用者ユーザーが初めてログオンする前(管理者)' }
    2 = @{ Min = 200; Max = 299;          Admin = $true;  Label = '第2段: 使用者ユーザーで一度ログオンしたあと(管理者)' }
    3 = @{ Min = 300; Max = 399; Admin = $false; Label = '第3段: 使用者ユーザーで(管理者でなくてよい)' }
}

# どの段を流すか(指定が無ければ聞く)
if ($Phase -eq 0) {
    Write-Host 'どの段を流しますか?' -ForegroundColor Cyan
    1..3 | ForEach-Object { Write-Host "  $_ : $($PHASES[$_].Label)" }
    while ($Phase -eq 0) {
        $a = (Read-Host '番号(Enterだけで中止)').Trim()
        if (-not $a) { Write-Host '中止しました。' -ForegroundColor Yellow; exit 0 }
        if ($a -match '^[1-3]$') { $Phase = [int]$a }
    }
}
$ph = $PHASES[$Phase]
if ($From) { $ph.Min = [Math]::Max($ph.Min, $From); $ph.Label += " $From から" }
if ($To)   { $ph.Max = [Math]::Min($ph.Max, $To);   $ph.Label += " $To まで" }

# 管理者が要る段か / 第3段を管理者で流そうとしていないか
$isAdmin = Test-KittingAdmin
if ($ph.Admin -and -not $isAdmin) {
    Write-Host "$($ph.Label) は、PowerShell を「管理者として実行」で開いて流してください。" -ForegroundColor Red
    exit 1
}
if (-not $ph.Admin -and $isAdmin) {
    Write-Host "今のユーザー($env:USERNAME)は管理者として実行しています。第3段は、その設定を使う使用者ユーザーで流すものです。" -ForegroundColor Yellow
    if (-not (Read-KittingYesNo 'このまま続けますか?')) { Write-Host '中止しました。' -ForegroundColor Yellow; exit 0 }
}

$here = $PSScriptRoot

# ログの置き場所。キッティングのフォルダー(USB)だけに書き、PC には残さない。書けないときは、ログなしで流す
$logDir = Join-Path (Split-Path $here -Parent) 'log'
$canLog = $false
try {
    [void][IO.Directory]::CreateDirectory($logDir)
    $probe = Join-Path $logDir "write_test_$PID.tmp"
    [IO.File]::WriteAllText($probe, '')
    [IO.File]::Delete($probe)
    $canLog = $true
} catch {
    Write-Host "[注意] ログを書けないので、ログなしで流します: $logDir" -ForegroundColor Yellow
}
$logBase   = 'kitting_{0}_{1}_{2:yyyyMMdd_HHmmss}' -f $Phase, $env:COMPUTERNAME, (Get-Date)
$log       = Join-Path $logDir "$logBase.log"          # 成否のまとめ
$logDetail = Join-Path $logDir "${logBase}_詳細.log"   # 画面に出た内容の全部

# ───────── 見た目のための関数 ─────────
$RULE_W = 66   # 線の長さ(半角の文字数)

# 画面に色付きで出して、ログにも同じ文字を残す
function Out-Line([string]$Text = '', [string]$Color = 'Gray') {
    Write-Host $Text -ForegroundColor $Color
    if ($canLog) { Add-Content -LiteralPath $log -Value $Text -Encoding UTF8 }
}
# 全角は2、半角は1として見た目の幅を数える
function Get-DisplayWidth([string]$s) {
    $w = 0
    foreach ($c in $s.ToCharArray()) { if ([int]$c -gt 0xFF) { $w += 2 } else { $w += 1 } }
    $w
}
# 見た目の幅でそろえる(右に空白を足す。長すぎるときは切って .. を付ける)
function Format-Pad([string]$s, [int]$Width) {
    if ((Get-DisplayWidth $s) -gt $Width) {
        $cut = ''
        foreach ($c in $s.ToCharArray()) {
            if ((Get-DisplayWidth ($cut + $c)) -gt ($Width - 2)) { break }
            $cut += $c
        }
        $s = $cut + '..'
    }
    $s + (' ' * [Math]::Max(0, $Width - (Get-DisplayWidth $s)))
}
function Format-Elapsed([TimeSpan]$t) {
    if ($t.TotalSeconds -lt 60) { return '{0}秒' -f [int][Math]::Floor($t.TotalSeconds) }
    if ($t.TotalHours -lt 1)    { return '{0}分{1:00}秒' -f [int][Math]::Floor($t.TotalMinutes), $t.Seconds }
    '{0}時間{1:00}分' -f [int][Math]::Floor($t.TotalHours), $t.Minutes
}
function Set-Title([string]$s) {
    try { $Host.UI.RawUI.WindowTitle = $s } catch { }
}

# 上の $Run の行に書いた説明(# のあと)を、番号ごとに読み取って画面に出す
$desc = @{}
foreach ($line in (Get-Content -Path $PSCommandPath -Encoding UTF8)) {
    if ($line -match '^\s*(\d+)\s*#\s*(.+?)\s*$') { $desc[[int]$Matches[1]] = $Matches[2] }
}

# フォルダ内の「先頭が数字の *.ps1」を 番号→ファイル で対応付ける(親自身は除外)
$byNum = @{}
$dupWarn = @()
Get-ChildItem -Path $here -Filter *.ps1 -File | ForEach-Object {
    if ($_.FullName -eq $PSCommandPath) { return }
    if ($_.Name -match '^\s*(\d+)') {
        $n = [int]$Matches[1]
        if ($byNum.ContainsKey($n)) {
            $dupWarn += "番号が重複しています: $n -> $($byNum[$n].Name) / $($_.Name)(先に見つかった方を使用)"
        } else {
            $byNum[$n] = $_
        }
    }
}

# この段で流す番号
$steps = @($Run | ForEach-Object { [int]$_ } | Where-Object { $_ -ge $ph.Min -and $_ -le $ph.Max })

# 「0_流す手順を選ぶ.bat」でオフにした番号(手順の選択.txt。無ければ全部流す)
$SELECT_FILE = Join-Path (Split-Path $here -Parent) 'config\手順の選択.txt'
$offSet = @{}
if (Test-Path -LiteralPath $SELECT_FILE) {
    foreach ($line in (Get-Content -LiteralPath $SELECT_FILE -Encoding UTF8)) {
        if ($line -match '^\s*(\d+)\s*$') { $offSet[[int]$Matches[1]] = $true }
    }
}

# 前に区切って終わっていれば、続きから流すかを聞く。区切った場所は log の「続きから.txt」に「SID 番号」で残してある
#   (PC名は再起動で変わるので、PCごとに違うユーザーの SID で見分ける)
$RESUME_FILE = Join-Path $logDir '続きから.txt'
$mySid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
function Get-ResumeLines { @(Get-Content -LiteralPath $RESUME_FILE -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -match '^S-1-\S+ \d+$' }) }
# このユーザーの分を書き換える($Num が 0 なら消すだけ)。書けたら $true を返す
function Set-ResumeStep([int]$Num) {
    $lines = @(Get-ResumeLines | Where-Object { -not $_.StartsWith("$mySid ") })
    if ($Num) { $lines += "$mySid $Num" }
    try {
        [IO.File]::WriteAllLines($RESUME_FILE, [string[]]$lines, (New-Object Text.UTF8Encoding($true)))
        return $true
    } catch { return $false }
}
$resume = Get-ResumeLines | Where-Object { $_.StartsWith("$mySid ") } | Select-Object -Last 1
if ($resume) {
    $resumeNum = [int]$resume.Split(' ')[1]
    if ($resumeNum -in $steps) {
        Write-Host "`n前回は途中で区切りました。続きは $resumeNum($($desc[$resumeNum]))からです。" -ForegroundColor Cyan
        if (Read-KittingYesNo '続きから流しますか?(N なら最初から)') {
            $steps = @($steps[[array]::IndexOf($steps, $resumeNum)..($steps.Count - 1)])
            $ph.Label += '(続き)'
        }
        [void](Set-ResumeStep 0)
    }
}
$offCount = @($steps | Where-Object { $offSet.ContainsKey($_) }).Count
$total = $steps.Count - $offCount
# 画面に出る内容を、詳細ログにも残す
$transcript = $false
if ($canLog) {
    try { Start-Transcript -LiteralPath $logDetail -ErrorAction Stop | Out-Null; $transcript = $true }
    catch { Write-Host "  [注意] 詳細ログを始められませんでした: $($_.Exception.Message)" -ForegroundColor Yellow }
}

# ───────── 開始の看板 ─────────
$cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
$model = if ($cs) { ('{0} {1}' -f $cs.Manufacturer, $cs.Model).Trim() } else { '不明' }
$startAt = Get-Date

Out-Line ''
Out-Line ('=' * $RULE_W) 'Cyan'
Out-Line '   P C   キ ッ テ ィ ン グ' 'White'
Out-Line ('   ' + $ph.Label) 'Cyan'
Out-Line ('-' * $RULE_W) 'DarkCyan'
# 102 で名前を変えて再起動を待っている間は、前のPC名を出さない
if (-not (Test-KittingRenamePending)) { Out-Line ('   PC名     : ' + $env:COMPUTERNAME) 'Gray' }
Out-Line ('   機種     : ' + $model) 'Gray'
Out-Line ('   ユーザー : ' + $env:USERNAME + $(if ($isAdmin) { '(管理者として実行中)' } else { '' })) 'Gray'
Out-Line ('   開始     : ' + $startAt.ToString('yyyy-MM-dd HH:mm:ss')) 'Gray'
Out-Line ('   手順の数 : ' + $total + $(if ($offCount) { "(オフにした手順 $offCount)" } else { '' })) 'Gray'
Out-Line ('   ログ     : ' + $(if ($canLog) { $log } else { 'なし(書けないため)' })) 'DarkGray'
Out-Line ('=' * $RULE_W) 'Cyan'
foreach ($w in $dupWarn) { Out-Line "  [注意] $w" 'Yellow' }

# 結果の一覧を画面とログに出す
function Show-Summary([string]$Suffix = '') {
    $ok   = @($results | Where-Object State -eq 'OK').Count
    $ng   = @($results | Where-Object State -eq 'NG').Count
    $skip = @($results | Where-Object State -eq 'SKIP').Count
    $none = @($results | Where-Object State -eq 'NONE').Count
    $off  = @($results | Where-Object State -eq 'OFF').Count
    $allTime = Format-Elapsed ((Get-Date) - $startAt)

    Out-Line ''
    Out-Line ''
    Out-Line ('=' * $RULE_W) 'Cyan'
    Out-Line ('   結果   ' + $ph.Label + $Suffix) 'White'
    Out-Line ('-' * $RULE_W) 'DarkCyan'
    foreach ($r in $results) {
        switch ($r.State) {
            'OK'    { $mark = '○'; $color = 'Green' }
            'NG'    { $mark = '×'; $color = 'Red' }
            'OFF'   { $mark = '－'; $color = 'DarkGray' }
            default { $mark = '－'; $color = 'Yellow' }
        }
        $time = switch ($r.State) { 'NONE' { '' } 'OFF' { 'オフ' } default { Format-Elapsed $r.Time } }
        $time = (' ' * [Math]::Max(0, 8 - (Get-DisplayWidth $time))) + $time   # 時間は右にそろえる
        $line = '   {0} {1:000}  {2}{3}' -f $mark, $r.Num, (Format-Pad $r.Label 44), $time
        Out-Line $line $color
        if ($r.Note) { Out-Line ('          ' + $r.Note) $color }
    }
    Out-Line ('-' * $RULE_W) 'DarkCyan'
    $sumColor = if ($ng -gt 0) { 'Red' } elseif ($none -gt 0) { 'Yellow' } else { 'Green' }
    Out-Line ('   成功 {0} / 失敗 {1} / とばした {2} / 見つからない {3} / オフ {4}    かかった時間 {5}' -f $ok, $ng, $skip, $none, $off, $allTime) $sumColor
    if ($canLog) {
        Out-Line ('   ログ: ' + $log) 'DarkGray'
        Out-Line ('   詳細: ' + $logDetail) 'DarkGray'
    }
    Out-Line ('=' * $RULE_W) 'Cyan'
}

# ───────── 1つずつ実行 ─────────
$results = @()
$needRestart = $false
$signOut = $false
$pauseNext = 0   # 区切ったとき、次に流す番号
$KITTING_RUNNER = $true   # 子のスクリプトが、ここから流されているかを見分けるための印
$i = 0
foreach ($n in $steps) {
    $label = if ($desc.ContainsKey($n)) { $desc[$n] } else { '' }
    if ($offSet.ContainsKey($n)) {   # 選択でオフにした手順は流さない
        $results += [pscustomobject]@{ Num = $n; Label = $label; State = 'OFF'; Note = ''; Time = [TimeSpan]::Zero }
        continue
    }
    $i++
    $counter = '[{0,2}/{1}]' -f $i, $total
    Set-Title ("キッティング 第{0}段  {1}  {2:000} {3}" -f $Phase, $counter, $n, $label)

    Out-Line ''
    Out-Line ('-' * $RULE_W) 'DarkCyan'
    Out-Line (" {0}  {1:000}  {2}" -f $counter, $n, $label) 'White'
    $file = $byNum[$n]
    if (-not $file) {
        Out-Line ('-' * $RULE_W) 'DarkCyan'
        Out-Line "  － 番号 $n の *.ps1 が見つかりません" 'Yellow'
        $results += [pscustomobject]@{ Num = $n; Label = $label; State = 'NONE'; Note = 'ファイルなし'; Time = [TimeSpan]::Zero }
        continue
    }
    Out-Line ("      " + $file.Name) 'DarkGray'
    Out-Line ('-' * $RULE_W) 'DarkCyan'
    # 途中で再起動がかかる手順は、終わったあとの一覧を出せないことがあるので、先にここまでの結果を出しておく
    if ($n -in $REBOOT_STEPS -and $results.Count -gt 0) { Show-Summary "(${n} の前まで)" }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $state = 'OK'; $note = ''
    $global:LASTEXITCODE = 0   # 子のスクリプトの exit はグローバルの値に入るので、グローバルの方を見る
    try {
        & $file.FullName
        switch ($global:LASTEXITCODE) {
            $EXIT_OK      { }
            $EXIT_SKIP    { $state = 'SKIP'; $note = 'とばしました' }
            $EXIT_RESTART { $needRestart = $true; $note = '再起動すると反映されます' }
            $EXIT_SIGNOUT { $signOut = $true; $note = 'サインアウトします' }
            default       { $state = 'NG'; $note = "終了コード $global:LASTEXITCODE" }
        }
    } catch {
        $state = 'NG'; $note = $_.Exception.Message
    }
    $sw.Stop()
    $el = Format-Elapsed $sw.Elapsed

    if ($state -eq 'OK') {
        Out-Line ("  ○ 成功   ({0})" -f $el) 'Green'
    } elseif ($state -eq 'SKIP') {
        Out-Line ("  － とばしました   ({0})" -f $el) 'Yellow'
    } else {
        Out-Line ("  × 失敗   {0}   ({1})" -f $note, $el) 'Red'
    }
    $results += [pscustomobject]@{ Num = $n; Label = $label; State = $state; Note = $note; Time = $sw.Elapsed }

    if ($state -eq 'NG' -and $StopOnError) {
        Out-Line '  -StopOnError のため、ここで止めます。' 'Yellow'
        break
    }
    if ($signOut) { break }   # 残りの手順は、ログオンし直してから流す

    if ($n -in $PAUSE_STEPS) {
        $rest = @($steps | Select-Object -Skip ([array]::IndexOf($steps, $n) + 1) | Where-Object { -not $offSet.ContainsKey($_) })
        if ($rest.Count -gt 0) {
            Write-Host "`n--- このまま続けるか、ここで区切るか ---" -ForegroundColor Cyan
            if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') {
                Write-Host '  Windows Update が、再起動を待っています。' -ForegroundColor Yellow
            }
            Write-Host "  1 : このまま続ける(次は $($rest[0]) $($desc[$rest[0]]))"
            Write-Host '  2 : ここで区切る(再起動するとき。あとで続きから流せる)'
            do { $a = (Read-Host '番号').Trim() } until ($a -match '^[12１２]$')
            if ($a -match '^[2２]$') { $pauseNext = $rest[0]; break }
        }
    }
}

# ───────── 結果のまとめ ─────────
if ($signOut) { Show-Summary '(サインアウトの前まで)' }
elseif ($pauseNext) { Show-Summary '(区切るまで)' }
else { Show-Summary }
$ng   = @($results | Where-Object State -eq 'NG').Count
$ok   = @($results | Where-Object State -eq 'OK').Count
$none = @($results | Where-Object State -eq 'NONE').Count

Set-Title ("キッティング 第{0}段  完了  成功 {1} / 失敗 {2}" -f $Phase, $ok, $ng)

# ───────── 次にやることの案内 ─────────
if ($transcript) { Stop-Transcript | Out-Null }

# 100 でサインアウトを選んだとき(ログを書き終えてからサインアウトする)
if ($signOut) {
    if (Invoke-KittingSignOut) { exit 0 }
    exit 1
}

# 区切ったとき
if ($pauseNext) {
    Write-Host "`n  ここで区切りました。再起動してかまいません。" -ForegroundColor Cyan
    Write-Host "  再起動したら、$env:USERNAME でログオンして、同じ .bat をもう一度流してください。"
    if (Set-ResumeStep $pauseNext) { Write-Host "  続き($pauseNext $($desc[$pauseNext]))から流せます。" }
    else { Write-Host "  [注意] 区切った場所を記録できませんでした。最初から流れるので、済んだ手順は Enter でとばしてください。" -ForegroundColor Yellow }
}
elseif ($needRestart) {
    Write-Host "`n  再起動すると反映される設定があります。全部の段が終わったあとに、1回だけ再起動してください。" -ForegroundColor Yellow
}
if ($ng -gt 0 -or $none -gt 0) { exit 1 }
exit 0
