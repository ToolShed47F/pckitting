<#
.SYNOPSIS
    キッティング用: DocuCentre / Apeos のプリンターを、全部「白黒・片面(両面しない)」が既定になるようにする。

.DESCRIPTION
    「プリンターのプロパティ」→「詳細設定」→「標準の設定」で、カラーモードを白黒、両面を「しない」にして OK を押すのと同じ。
    プリンター自体の既定値(PC全体の既定)を変えるので、まだ個人の設定を持っていないユーザー全員に効く。

    富士フイルムのドライバーは、色の設定を Windows 標準の「カラー/白黒」の印ではなく、
    ドライバー専用の見えない部分にしまっている。標準の印を書き換えても印刷画面はカラーのままになるので、
    ドライバーごとに調べた「色が入っている場所(何バイト目か)」を直接白黒にして、確認もそこを読む。
    両面は、Windows 標準の欄(94 バイト目。1 = しない / 2 = 長辺とじ / 3 = 短辺とじ)を書き換えれば、
    印刷画面も「しない」になる(下の4つのドライバーで確認済み)。機種ごとに調べなくてよい。
      1. 対象のプリンターと、ドライバー名、今の既定(色と両面)を表示
      2. 下の $DRIVERS に載っているドライバーなら、色の場所を白黒(1)にする。両面は 1(しない)にして、一緒に書き込む
      3. 書き込んだあとにもう一度読み直して、白黒と片面になったかを確かめる
      4. 実行したユーザー(キッティング中の admin など)の、そのプリンターの個人の設定を消す
         (設定アプリの「印刷設定」は個人の設定が優先されるため。消すと PC 全体の既定が見える)
    $DRIVERS に載っていないドライバーは、両面だけ変えて、色は触らずに [NG] を出す。
    ドライバーのバージョンが表と違うときは注意を出したうえで、次の確認が合えば進める。
    データの長さは、PCによって 32 バイト短いことがあり、そのときは色の場所も 32 だけ前にずれる(両方に対応)。
    長さがどちらでもないとき、色の場所の値が 0(カラー)でも 1(白黒)でもないときは、
    色の場所がずれている可能性があるので、色は触らずに [NG] を出す。

    新しい機種を足すときは、そのドライバーで「標準の設定」を白黒にしたときとカラーにしたときの
    HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers\<プリンター名> の「Default DevMode」を比べて、
    違うバイトの場所(白黒=1 / カラー=0)と、データの長さ、ドライバーのバージョンを $DRIVERS に書き足す。
    ドライバーを新しいバージョンにしたときも、同じように調べ直して $DRIVERS を直す。

.EXAMPLE
    .\158-Set-PrintersMonochrome.ps1

.NOTES
    管理者として開いたPowerShellで実行すること。
    プリンターを追加(106-Add-Printers.ps1)したあとに実行すること。
    実行したユーザーの個人の設定は消すので、そのユーザーも白黒・片面になる。
    ほかに、すでにそのプリンターの「印刷設定」を保存したことがあるユーザーがいれば、個人の設定が優先されるので、
    そのユーザーだけは自分の「印刷設定」で変える。
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む

# 対象にするプリンター(名前かドライバー名に入っていれば対象)
$PATTERNS = @('*DocuCentre*', '*Apeos*')

# ドライバーごとの「色が入っている場所」。白黒 = 1 / カラー = 0
#   Enabled: $true なら白黒にする。$false にすると、そのドライバーのプリンターは対象から外す(何も表示しない)
#   Driver : ドライバー名に入っていれば、このドライバーとみなす
#   Version: 調べたときのドライバーのバージョン。違っても、データの長さと色の場所の値(白黒/カラー)が合えば進める
#   Length : 設定データ(Default DevMode)の長さ。これか、これより 32 短いもの以外は、別物とみなして色を触らない
#   Offset : 色が入っている場所(先頭を 0 番目として数える)。長さが 32 短いときは、ここも 32 前になる
$DRIVERS = @(
    @{ Enabled = $false; Label = 'DocuCentre-VI C3371(FF K043a)'; Driver = '*DocuCentre-VI C3371*'; Version = '6.10.8.1'; Length = 1744; Offset = 1204 }
    @{ Enabled = $true;  Label = 'DocuCentre-VI C2271(FF K043a)'; Driver = '*DocuCentre-VI C2271*'; Version = '6.10.8.1'; Length = 1744; Offset = 1204 }
    @{ Enabled = $true;  Label = 'Apeos C4570';                    Driver = '*C4570*';               Version = '7.1.22.8'; Length = 1916; Offset = 1188 }
    @{ Enabled = $true;  Label = 'ApeosPort C3070(FF K006a)';     Driver = '*ApeosPort C3070*';     Version = '6.13.5.1'; Length = 1772; Offset = 1212 }
    @{ Enabled = $true;  Label = 'DocuCentre-VII C3373(FF K013a)'; Driver = '*DocuCentre-VII C3373*'; Version = '6.12.9.1'; Length = 1776; Offset = 1220 }
)

$MONO  = 1
$COLOR = 0
$SHORT = 32           # 短い形のときに、長さと色の場所が減る分
$DUPLEX_OFFSET = 94   # 両面の欄(dmDuplex)の場所。Windows の決まりなので、どのドライバーでも同じ
$SIMPLEX = 1          # 両面しない

function Exit-Script([int]$Code) {
    exit $Code
}

# プリンター自体の既定値(PC全体の既定)を書き込むための Windows の機能
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

public static class PrinterGlobalDevMode {
    [StructLayout(LayoutKind.Sequential)]
    struct PRINTER_DEFAULTS { public IntPtr pDatatype; public IntPtr pDevMode; public int DesiredAccess; }

    [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool OpenPrinter(string pPrinterName, out IntPtr phPrinter, ref PRINTER_DEFAULTS pDefault);

    [DllImport("winspool.drv", SetLastError = true)]
    static extern bool ClosePrinter(IntPtr hPrinter);

    [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool SetPrinter(IntPtr hPrinter, int Level, IntPtr pPrinter, int Command);

    // PRINTER_INFO_8(プリンター全体の既定の DEVMODE)を書き込む
    public static void Set(string name, byte[] devMode) {
        PRINTER_DEFAULTS pd = new PRINTER_DEFAULTS();
        pd.DesiredAccess = 0x000F000C;   // PRINTER_ALL_ACCESS
        IntPtr h;
        if (!OpenPrinter(name, out h, ref pd)) throw new Win32Exception(Marshal.GetLastWin32Error());
        IntPtr pDm = Marshal.AllocHGlobal(devMode.Length);
        IntPtr pInfo = Marshal.AllocHGlobal(IntPtr.Size);
        try {
            Marshal.Copy(devMode, 0, pDm, devMode.Length);
            Marshal.WriteIntPtr(pInfo, pDm);
            if (!SetPrinter(h, 8, pInfo, 0)) throw new Win32Exception(Marshal.GetLastWin32Error());
        } finally {
            Marshal.FreeHGlobal(pDm);
            Marshal.FreeHGlobal(pInfo);
            ClosePrinter(h);
        }
    }
}
'@

# 実行したユーザーの、そのプリンターの個人の設定を消す(PC全体の既定が見えるようにする)
function Remove-UserDevMode([string]$Name) {
    $removed = $false
    foreach ($k in 'HKCU:\Printers\DevModePerUser', 'HKCU:\Printers\DevModes2') {
        if ($null -ne (Get-ItemProperty -Path $k -Name $Name -ErrorAction SilentlyContinue)) {
            Remove-ItemProperty -Path $k -Name $Name -ErrorAction SilentlyContinue
            $removed = $true
        }
    }
    return $removed
}

# プリンター自体の既定値(PC全体の既定)を読む
function Get-GlobalDevMode([string]$Name) {
    $key = "HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers\$Name"
    $v = (Get-ItemProperty -Path $key -Name 'Default DevMode' -ErrorAction SilentlyContinue).'Default DevMode'
    if ($null -eq $v) { return $null }
    return , ([byte[]]$v)   # 先頭の , は、配列をばらさずに1つのまま返すため
}

# ドライバーのバージョンを「6.10.8.1」の形で返す
function Get-DriverVersionText([string]$DriverName) {
    $d = Get-PrinterDriver -Name $DriverName -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $d) { return '不明' }
    $v = [uint64]$d.DriverVersion
    return '{0}.{1}.{2}.{3}' -f (($v -shr 48) -band 0xffff), (($v -shr 32) -band 0xffff), (($v -shr 16) -band 0xffff), ($v -band 0xffff)
}

function Find-DriverInfo([string]$DriverName) {
    foreach ($d in $DRIVERS) { if ($DriverName -like $d.Driver) { return $d } }
    return $null
}

# データの長さから、色が入っている場所を返す(長さが合わなければ $null)
function Get-ColorOffset($DevMode, $Info) {
    if ($null -eq $DevMode -or $null -eq $Info) { return $null }
    if ($DevMode.Length -eq $Info.Length) { return $Info.Offset }
    if ($DevMode.Length -eq $Info.Length - $SHORT) { return $Info.Offset - $SHORT }
    return $null
}

function Get-DuplexText($DevMode) {
    if ($null -eq $DevMode -or $DevMode.Length -lt 220) { return '不明' }
    if (-not ([BitConverter]::ToUInt32($DevMode, 72) -band 0x1000)) { return '両面の機能なし' }   # dmFields に DM_DUPLEX が無い
    switch ([BitConverter]::ToInt16($DevMode, $DUPLEX_OFFSET)) {
        1       { return '片面' }
        2       { return '長辺とじ' }
        3       { return '短辺とじ' }
        default { return '不明' }
    }
}

function Get-ColorText($DevMode, $Info) {
    if ($null -eq $Info) { return '不明(未対応のドライバー)' }
    $offset = Get-ColorOffset $DevMode $Info
    if ($null -eq $offset) { return '不明(データの形が違う)' }
    switch ($DevMode[$offset]) {
        $MONO   { return '白黒' }
        $COLOR  { return 'カラー' }
        default { return "不明($($DevMode[$offset]))" }
    }
}

if (-not (Test-KittingAdmin)) {
    Write-Host 'PowerShellを「管理者として実行」で開き直してください。' -ForegroundColor Red
    Exit-Script 1
}

Write-Host '=== DocuCentre / Apeos のプリンターを白黒・片面にする ===' -ForegroundColor Cyan

$targets = @(Get-Printer | Where-Object {
    $p = $_
    $PATTERNS | Where-Object { $p.Name -like $_ -or $p.DriverName -like $_ }
} | Where-Object {
    # 表で無効(Enabled = $false)にしたドライバーのプリンターは、最初から対象に入れない
    $i = Find-DriverInfo $_.DriverName
    $null -eq $i -or $i.Enabled
} | Sort-Object Name)

if ($targets.Count -eq 0) {
    Write-Host 'DocuCentre / Apeos のプリンターが見つかりません。先にプリンターを追加してください。' -ForegroundColor Yellow
    Exit-Script $EXIT_SKIP
}

Write-Host "`n--- 対象のプリンター ---" -ForegroundColor Cyan
$targets | Select-Object @{ n = 'プリンター'; e = { $_.Name } },
                         @{ n = 'ドライバー'; e = { $_.DriverName } },
                         @{ n = '色'; e = { Get-ColorText (Get-GlobalDevMode $_.Name) (Find-DriverInfo $_.DriverName) } },
                         @{ n = '両面'; e = { Get-DuplexText (Get-GlobalDevMode $_.Name) } } |
    Format-Table -AutoSize | Out-Host

$ng = $false
foreach ($t in $targets) {
    $info = Find-DriverInfo $t.DriverName
    $dm = Get-GlobalDevMode $t.Name
    # データの中に書いてある長さ(dmSize + dmDriverExtra)と、実際の長さが合っているか
    if ($null -eq $dm -or $dm.Length -lt 220 -or ([BitConverter]::ToUInt16($dm, 68) + [BitConverter]::ToUInt16($dm, 70)) -ne $dm.Length) {
        Write-Host "[NG] $($t.Name): 既定の設定が読めないか、データの形が想定と違うので触りません" -ForegroundColor Red
        $ng = $true
        continue
    }
    $changed = $false

    # 1. 両面(標準の欄なので、どのドライバーでも同じ場所)
    if ((Get-DuplexText $dm) -notin '片面', '両面の機能なし') {
        [BitConverter]::GetBytes([int16]$SIMPLEX).CopyTo($dm, $DUPLEX_OFFSET)
        $changed = $true
    }

    # 2. 白黒(ドライバーごとの場所。場所がわからなければ、両面だけ変える)
    $offset = Get-ColorOffset $dm $info
    $colorOk = $false
    if ($null -eq $info) {
        Write-Host "[NG] $($t.Name): ドライバー「$($t.DriverName)」は色の場所がまだわかっていないので、白黒にしません" -ForegroundColor Red
        $ng = $true
    } elseif ($null -eq $offset) {
        Write-Host "[NG] $($t.Name): 設定データの長さが想定と違うので、白黒にしません(長さ $($dm.Length)、想定 $($info.Length) か $($info.Length - $SHORT))" -ForegroundColor Red
        $ng = $true
    } elseif ($dm[$offset] -ne $MONO -and $dm[$offset] -ne $COLOR) {
        Write-Host "[NG] $($t.Name): 色の場所の値が $($dm[$offset]) で、0(カラー)でも 1(白黒)でもないので、白黒にしません" -ForegroundColor Red
        $ng = $true
    } else {
        $colorOk = $true
        $ver = Get-DriverVersionText $t.DriverName
        if ($ver -ne $info.Version) {
            Write-Host "  $($t.Name): ドライバーのバージョンが $ver で、調べたとき($($info.Version))と違います。データの形は同じなので進めます" -ForegroundColor Yellow
        }
        if ($dm[$offset] -ne $MONO) { $dm[$offset] = $MONO; $changed = $true }
    }

    # 3. 書き込んで、読み直して確かめる
    if ($changed) {
        try {
            [PrinterGlobalDevMode]::Set($t.Name, $dm)
        } catch {
            Write-Host "[NG] $($t.Name) を設定できませんでした: $($_.Exception.Message)" -ForegroundColor Red
            $ng = $true
            continue
        }
        Start-Sleep -Seconds 1
        $dm = Get-GlobalDevMode $t.Name
    }
    $nowColor  = Get-ColorText $dm $info
    $nowDuplex = Get-DuplexText $dm
    if ($nowDuplex -notin '片面', '両面の機能なし' -or ($colorOk -and $nowColor -ne '白黒')) {
        Write-Host "[NG] $($t.Name) は書き込みましたが、確認すると「$nowColor / $nowDuplex」です" -ForegroundColor Red
        $ng = $true
        continue
    }
    $what = if ($colorOk) { "$nowColor / $nowDuplex" } else { $nowDuplex }
    if ($changed) { Write-Host "[OK] $($t.Name) を「$what」にしました" -ForegroundColor Green }
    else          { Write-Host "[OK] $($t.Name) はもう「$what」です" -ForegroundColor Green }

    if (Remove-UserDevMode $t.Name) {
        Write-Host "     $env:USERNAME の個人の設定を消しました(印刷設定も同じになります)"
    }
}

if ($ng) {
    Write-Host "`nうまくいかなかったプリンターは、「プリンターのプロパティ」→「詳細設定」→「標準の設定」で、白黒と両面「しない」にしてください。" -ForegroundColor Yellow
    Exit-Script 1
}
Exit-Script 0
