<#
.SYNOPSIS
    キッティング用:
    プライベートネットワークの「ファイルとプリンターの共有」をONにする。

.DESCRIPTION
    Windows 11の以下の設定を対象とする。

    設定
      → ネットワークとインターネット
      → ネットワークの詳細設定
      → 共有の詳細設定
      → プライベート ネットワーク
      → ファイルとプリンターの共有

    WindowsファイアウォールのCOM API
    (HNetCfg.FwPolicy2)を使用する。

    プライベートプロファイルのみを指定して、
    ファイルとプリンターの共有規則グループを有効化する。

    パブリック・ドメインの既存設定は変更しない。
    ネットワーク探索の設定は変更しない。

    グループは表示名ではなく内部識別子を使用するため、
    日本語版・英語版Windowsの両方に対応する。

.EXAMPLE
    .\118-Enable-FileAndPrinterSharing.ps1

.NOTES
    対象: Windows 11 / Windows PowerShell 5.1

    管理者権限で実行すること。

    ネットワークがパブリックの場合は、
    先に115-Set-NetworkPrivate.ps1を実行すること。

    正常終了: exit 0
    異常終了: exit 1
#>
. (Join-Path $PSScriptRoot 'Kitting-Common.ps1')   # 共通の関数を読み込む


$ErrorActionPreference = 'Stop'


# ==========================================
# 設定値
# ==========================================

# ファイルとプリンターの共有グループ
$FPS_GROUP = '@FirewallAPI.dll,-28502'

# NET_FW_PROFILE2_PRIVATE
$PROFILE_PRIVATE = 2

# ネットワーク種別の日本語表示
$CATEGORY_JA = @{
    Public              = 'パブリック'
    Private             = 'プライベート'
    DomainAuthenticated = 'ドメイン'
}


# ==========================================
# 関数
# ==========================================

# 規則がプライベートに適用されるか確認
function Test-PrivateRule {

    param(
        [Parameter(Mandatory = $true)]
        $Rule
    )

    $ruleProfile = "$($Rule.Profile)"

    return (
        $ruleProfile -eq 'Any' -or
        $ruleProfile -match '(^|,\s*)Private($|,)'
    )
}


# ファイアウォール規則の取得
function Get-FPSRules {

    $allRules = @(
        Get-NetFirewallRule -ErrorAction Stop |
            Where-Object {
                $_.Group -eq $FPS_GROUP
            }
    )

    return $allRules
}


# 規則の一覧表示
function Show-Rules {

    param(
        [AllowEmptyCollection()]
        [array]$Rules
    )

    if ($Rules.Count -eq 0) {

        Write-Host '対象の規則はありません。' `
            -ForegroundColor Yellow

        return
    }

    $Rules |
        Sort-Object DisplayName |
        Select-Object `
            @{ n = '規則'; e = { $_.DisplayName } },
            @{ n = 'プロファイル'; e = { "$($_.Profile)" } },
            @{ n = '有効'; e = {
                if ("$($_.Enabled)" -eq 'True') {
                    'オン'
                }
                else {
                    'オフ'
                }
            }} |
        Format-Table -AutoSize |
        Out-Host
}


# ==========================================
# メイン処理
# ==========================================

try {

    # --------------------------------------
    # 管理者権限の確認
    # --------------------------------------

    if (-not (Test-KittingAdmin)) {

        throw '管理者権限がありません。PowerShellを「管理者として実行」で開いてください。'
    }


    Write-Host ''
    Write-Host '=========================================' `
        -ForegroundColor Cyan

    Write-Host ' ファイルとプリンターの共有設定' `
        -ForegroundColor Cyan

    Write-Host '=========================================' `
        -ForegroundColor Cyan


    # --------------------------------------
    # ネットワークの状態確認
    # --------------------------------------

    Write-Host ''
    Write-Host '--- 現在のネットワーク ---'

    $profiles = @(Get-NetConnectionProfile -ErrorAction Stop)

    if ($profiles.Count -eq 0) {

        Write-Host '接続中のネットワークがありません。' `
            -ForegroundColor Yellow

    }
    else {

        $profiles |
            Select-Object `
                @{ n = 'アダプター'; e = { $_.InterfaceAlias } },
                @{ n = 'ネットワーク名'; e = { $_.Name } },
                @{ n = '種類'; e = {
                    $CATEGORY_JA["$($_.NetworkCategory)"]
                }} |
            Format-Table -AutoSize |
            Out-Host


        $publicProfiles = @(
            $profiles |
                Where-Object {
                    $_.NetworkCategory -eq 'Public'
                }
        )

        if ($publicProfiles.Count -gt 0) {

            Write-Host ''
            Write-Host '[注意] パブリックネットワークがあります。' `
                -ForegroundColor Yellow

            Write-Host 'この設定はプライベートネットワーク用です。'

            Write-Host '必要に応じて115-Set-NetworkPrivate.ps1を実行してください。'
        }
    }


    # --------------------------------------
    # ファイアウォール規則の取得
    # --------------------------------------

    Write-Host ''
    Write-Host '--- 共有規則の確認 ---'

    $allRules = @(Get-FPSRules)

    if ($allRules.Count -eq 0) {

        throw 'ファイルとプリンターの共有規則グループが見つかりません。'
    }


    $privateRules = @(
        $allRules |
            Where-Object {
                Test-PrivateRule $_
            }
    )

    if ($privateRules.Count -eq 0) {

        throw 'プライベートに適用できる共有規則が見つかりません。'
    }


    # --------------------------------------
    # 変更前の状態
    # --------------------------------------

    Write-Host ''
    Write-Host '--- 変更前 ---'

    Show-Rules $privateRules


    # --------------------------------------
    # COMオブジェクトの生成
    # --------------------------------------

    Write-Host ''
    Write-Host '--- Windowsファイアウォールの確認 ---'

    $fw = New-Object `
        -ComObject HNetCfg.FwPolicy2 `
        -ErrorAction Stop


    # --------------------------------------
    # 現在の共有設定
    # --------------------------------------

    $isEnabled = $fw.IsRuleGroupEnabled(
        $PROFILE_PRIVATE,
        $FPS_GROUP
    )


    if ($isEnabled) {

        Write-Host ''
        Write-Host '[OK] すでに有効になっています。' `
            -ForegroundColor Green

        Write-Host '設定の変更は不要です。'

    }
    else {

        # ----------------------------------
        # プライベートのみ有効化
        # ----------------------------------

        Write-Host ''
        Write-Host 'プライベートネットワークの共有を有効化します。'

        $fw.EnableRuleGroup(
            $PROFILE_PRIVATE,
            $FPS_GROUP,
            $true
        )


        # ----------------------------------
        # 設定結果の確認
        # ----------------------------------

        $isEnabled = $fw.IsRuleGroupEnabled(
            $PROFILE_PRIVATE,
            $FPS_GROUP
        )

        if (-not $isEnabled) {

            throw '共有規則グループを有効化できませんでした。'
        }


        Write-Host ''
        Write-Host '[OK] ファイルとプリンターの共有を有効化しました。' `
            -ForegroundColor Green
    }


    # --------------------------------------
    # 変更後の規則確認
    # --------------------------------------

    Write-Host ''
    Write-Host '--- 変更後 ---'

    $afterRules = @(
        Get-FPSRules |
            Where-Object {
                Test-PrivateRule $_
            }
    )

    Show-Rules $afterRules


    # --------------------------------------
    # 最終確認
    # --------------------------------------

    if (-not $fw.IsRuleGroupEnabled(
        $PROFILE_PRIVATE,
        $FPS_GROUP
    )) {

        throw '最終確認で共有設定が無効になっています。'
    }


    Write-Host ''
    Write-Host '=========================================' `
        -ForegroundColor Green

    Write-Host ' 設定完了' `
        -ForegroundColor Green

    Write-Host '=========================================' `
        -ForegroundColor Green

    Write-Host 'ファイルとプリンターの共有：ON'
    Write-Host '対象：プライベートネットワーク'
    Write-Host 'パブリック・ドメイン：既存設定を維持'
    Write-Host 'ネットワーク探索：変更なし'

    Write-Host ''
    Write-Host '終了コード：0' -ForegroundColor Green

    exit 0

}
catch {

    Write-Host ''
    Write-Host '=========================================' `
        -ForegroundColor Red

    Write-Host ' ファイルとプリンターの共有失敗' `
        -ForegroundColor Red

    Write-Host '=========================================' `
        -ForegroundColor Red

    Write-Host ''
    Write-Host 'エラーが発生しました。' `
        -ForegroundColor Red

    Write-Host $_.Exception.Message `
        -ForegroundColor Red

    Write-Host ''
    Write-Host '終了コード：1' `
        -ForegroundColor Red

    exit 1
}
