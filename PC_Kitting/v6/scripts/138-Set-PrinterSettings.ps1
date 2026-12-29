<#
.SYNOPSIS
    キッティング用(手作業): プリンター本体の情報を取得する画面を、1台ずつ開く。

.DESCRIPTION
    DocuCentre / Apeos のプリンターを1台ずつ、次の画面まで自動で開く。
      プリンターのプロパティ →「プリンター構成」→「プリンターとの通信設定」
    担当者は「プリンター本体から情報を取得」を押し、OK で閉じていく。
    プロパティの画面を閉じると、次のプリンターが開く。全部終わったら、うまくいったかを聞く。
    通信設定の画面まで自動で開けなかったときは、そこからは手で開いてもらう。
    いらないプリンター(XPS や OneNote)が残っているときだけ、最後に一覧の画面を開く。

.NOTES
    管理者として開いたPowerShellで実行すること。プリンターを追加(106-Add-Printers.ps1)したあとに実行すること。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

# 対象にするプリンター(名前かドライバー名に入っていれば対象。158 と同じ)
$PATTERNS = @('*DocuCentre*', '*Apeos*')
# 一覧に残っていたら消してもらうもの
$NAMES_UNNEEDED = @('*XPS Document Writer*', '*OneNote*')

$TAB         = 7                          # 「プリンター構成」のタブの番号(先頭が 0)。違っていれば、ボタンのあるタブを探す
$BUTTON_TEXT = 'プリンターとの通信設定'   # 押すボタンの文字(先頭が同じなら、それとみなす)

# 開いた画面の中のボタンを探して押すための Windows の機能
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class PrinterDialog {
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr p, EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, IntPtr l, uint flags, uint ms, out IntPtr result);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);

    // そのプロセスが出しているダイアログ(無ければ 0)
    public static IntPtr Find(int processId) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, l) => {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            StringBuilder c = new StringBuilder(64);
            GetClassName(h, c, 64);
            if (pid == processId && IsWindowVisible(h) && c.ToString() == "#32770") { found = h; return false; }
            return true;
        }, IntPtr.Zero);
        return found;
    }
    // 画面の中の、見えていて、文字が text で始まるもの(無ければ 0)
    public static IntPtr FindChild(IntPtr dialog, string text) {
        IntPtr found = IntPtr.Zero;
        EnumChildWindows(dialog, (h, l) => {
            StringBuilder s = new StringBuilder(256);
            GetWindowText(h, s, 256);
            if (IsWindowVisible(h) && s.ToString().StartsWith(text, StringComparison.Ordinal)) { found = h; return false; }
            return true;
        }, IntPtr.Zero);
        return found;
    }
    public static void Front(IntPtr h) { SetForegroundWindow(h); }
    // タブを切り替える(PSM_SETCURSEL)。タブの中身を作り終えるまで待つ(15秒まで)
    public static void SelectTab(IntPtr dialog, int index) {
        IntPtr r;
        SendMessageTimeout(dialog, 0x0465, (IntPtr)index, IntPtr.Zero, 0, 15000, out r);
    }
    // ボタンを押す(BM_CLICK)。開いた画面が閉じるのは待たない
    public static void Click(IntPtr button) { PostMessage(button, 0x00F5, IntPtr.Zero, IntPtr.Zero); }
}
'@

# 通信設定の画面を開く。開けたら $true
function Open-CommunicationDialog($Process) {
    $dialog = [IntPtr]::Zero
    for ($i = 0; $i -lt 120 -and $dialog -eq [IntPtr]::Zero -and -not $Process.HasExited; $i++) {   # プロパティが出るまで、60秒まで待つ
        Start-Sleep -Milliseconds 500
        $dialog = [PrinterDialog]::Find($Process.Id)
    }
    if ($dialog -eq [IntPtr]::Zero) { return $false }
    [PrinterDialog]::Front($dialog)
    Start-Sleep -Milliseconds 700

    $button = [PrinterDialog]::FindChild($dialog, $BUTTON_TEXT)
    for ($t = 0; $t -lt 15 -and $button -eq [IntPtr]::Zero; $t++) {   # タブの番号が違うドライバーなら、順に開いて探す
        [PrinterDialog]::SelectTab($dialog, $t)
        Start-Sleep -Milliseconds 200
        $button = [PrinterDialog]::FindChild($dialog, $BUTTON_TEXT)
    }
    if ($button -eq [IntPtr]::Zero) { return $false }
    [PrinterDialog]::Click($button)
    return $true
}

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    exit $EXIT_NG
}

Write-Host '=== プリンター本体の情報を取得する(手作業) ===' -ForegroundColor Cyan

$all = @(Get-Printer)
$targets = @($all | Where-Object {
    $p = $_
    $PATTERNS | Where-Object { $p.Name -like $_ -or $p.DriverName -like $_ }
} | Sort-Object Name)
$unneeded = @($all | Where-Object { $p = $_; $NAMES_UNNEEDED | Where-Object { $p.Name -like $_ } })

if ($targets.Count -eq 0 -and $unneeded.Count -eq 0) {
    Write-Host 'DocuCentre / Apeos のプリンターが見つかりません。先にプリンターを追加してください。' -ForegroundColor Yellow
    exit $EXIT_SKIP
}

# 1. 1台ずつ開く
if ($targets.Count -gt 0) {
    Write-Host @'

プリンターを1台ずつ、「プリンターとの通信設定」の画面まで開きます。
  1. 「プリンター本体から情報を取得」を押す
  2. 取得できたら、OK で閉じる(後ろのプロパティの画面も OK で閉じる)
閉じると、次のプリンターが開きます。
「プリンターの検索」が出たら、プリンターにつながっていません。キャンセルで全部閉じて、最後に N を入れてください。
'@ -ForegroundColor Yellow
}
$n = 0
foreach ($t in $targets) {
    $n++
    Write-Host "`n[$n/$($targets.Count)] $($t.Name) を開いています..." -ForegroundColor Cyan
    try {
        $proc = Start-Process rundll32.exe -ArgumentList "printui.dll,PrintUIEntry /p /n `"$($t.Name)`" /t$TAB" -PassThru -ErrorAction Stop
    } catch {
        Write-Host "[NG] 開けませんでした: $($_.Exception.Message)" -ForegroundColor Red
        continue
    }
    if (Open-CommunicationDialog $proc) {
        Write-Host '  開きました。画面を閉じると次へ進みます。'
    } elseif (-not $proc.HasExited) {
        Write-Host "  通信設定の画面を開けませんでした。「プリンター構成」のタブから「$BUTTON_TEXT」を押してください。" -ForegroundColor Yellow
    }
    while (-not $proc.HasExited) { Start-Sleep -Milliseconds 300 }
}

# 2. いらないプリンターが残っていれば、一覧を開く
if ($unneeded.Count -gt 0) {
    Write-Host "`n次のプリンターは使わないので、一覧の画面で選んで「削除」を押してください。" -ForegroundColor Yellow
    $unneeded | ForEach-Object { Write-Host "  ・$($_.Name)" }
    Start-Process 'ms-settings:printers'
}

# 3. うまくいったか
Write-Host ''
do {   # Enter だけか Y なら完了、N なら失敗。それ以外は打ち間違いとみなして聞き直す
    $a = (Read-Host '全部終わったら Enter(取得できないプリンターがあったときは N を入れて Enter)').Trim()
} until ($a -match '^[yYｙＹnNｎＮ]?$')
if ($a -match '^[nNｎＮ]$') {
    Write-Host '[NG] 取得できないプリンターがあったので、失敗として記録します' -ForegroundColor Red
    exit $EXIT_NG
}
Write-Host '[OK] プリンター本体の情報の取得を終えました' -ForegroundColor Green
exit $EXIT_OK
