# もとのファイル（src の .html）に共通部品（src\common）を埋め込んで、1ファイルで動くHTMLを作る
# 「@include common/名前」だけの行が、そのファイルの中身に置き換わる
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$src = $PSScriptRoot
$document = Split-Path -Parent $src

$targets = @(
    @{ From = 'pc-setup-template.html'; To = 'ManualTemplate/pc-setup-template.html' }
    @{ From = 'proposal-template.html'; To = 'ProposalTemplate/proposal-template.html' }
    @{ From = 'task-board.html';        To = 'TaskBoard/task-board.html' }
)

function Read-SourceLine([string]$Path) {
    $text = [IO.File]::ReadAllText($Path, $utf8).Replace("`r`n", "`n")
    if ($text.EndsWith("`n")) { $text = $text.Substring(0, $text.Length - 1) }
    return , $text.Split("`n")
}

function Expand-Source([string]$Path) {
    foreach ($line in (Read-SourceLine $Path)) {
        if ($line -match '^\s*@include\s+(\S+)\s*$') {
            $part = Join-Path $src $Matches[1]
            if (-not (Test-Path -LiteralPath $part)) { throw "部品が見つかりません: $part（$Path）" }
            Expand-Source $part
        }
        else { $line }
    }
}

# 全部組み立ててから書き込む。途中で失敗したときは、どのHTMLも変わらない
$built = foreach ($t in $targets) {
    $lines = @(Expand-Source (Join-Path $src $t.From))
    @{ To = $t.To; Text = ($lines -join "`n") + "`n" }
}
foreach ($b in $built) {
    $path = Join-Path $document $b.To
    if ((Test-Path -LiteralPath $path) -and [IO.File]::ReadAllText($path, $utf8).Replace("`r`n", "`n") -ceq $b.Text) {
        Write-Host "変更なし: $($b.To)"
    }
    else {
        [IO.File]::WriteAllText($path, $b.Text, $utf8)
        Write-Host "作成: $($b.To)"
    }
}
