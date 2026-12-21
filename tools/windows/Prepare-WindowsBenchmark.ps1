<#
.SYNOPSIS
  Prepare Windows 11 pour un benchmark equitable face a HamzaOS (a lancer en administrateur) puis le restaure.

.EXAMPLE
  .\Prepare-WindowsBenchmark.ps1 -Action On
  .\Prepare-WindowsBenchmark.ps1 -Action Off
  .\Prepare-WindowsBenchmark.ps1 -Action Info

.NOTES
  On : plan d'alimentation "Performances elevees" (cree s'il manque), ecran jamais eteint, Game Mode laisse tel quel.
  Les reglages du pilote graphique (vsync, mode d'alimentation ; panneau NVIDIA si portable Optimus) restent a verifier a la main, voir docs/BENCHMARK.md.
  Off : retablit le plan d'alimentation precedent.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('On', 'Off', 'Info')][string]$Action
)

$ErrorActionPreference = 'Stop'
$stateFile = Join-Path $env:TEMP 'hamza-bench-prev-scheme.txt'
$highPerf = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'

function Get-ActiveScheme {
    $line = (& powercfg /getactivescheme) | Out-String
    if ($line -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { return $Matches[1] }
    return $null
}

function Show-Info {
    $cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name
    $gpus = (Get-CimInstance Win32_VideoController | ForEach-Object { "$($_.Name) (pilote $($_.DriverVersion))" }) -join ' ; '
    $res = Get-CimInstance Win32_VideoController | Where-Object { $_.CurrentHorizontalResolution } | Select-Object -First 1
    $onAc = 'inconnu'
    $b = Get-CimInstance Win32_Battery
    if ($b) { if ($b.BatteryStatus -eq 2) { $onAc = 'secteur' } else { $onAc = 'BATTERIE' } } else { $onAc = 'secteur (pas de batterie)' }
    Write-Host ""
    Write-Host "### Fiche de test Windows (a joindre aux resultats)"
    Write-Host "| Element | Valeur |"
    Write-Host "|---|---|"
    Write-Host "| Date | $(Get-Date -Format 'yyyy-MM-dd HH:mm') |"
    Write-Host "| Systeme | $((Get-CimInstance Win32_OperatingSystem).Caption) build $((Get-CimInstance Win32_OperatingSystem).BuildNumber) |"
    Write-Host "| CPU | $cpu |"
    Write-Host "| GPU | $gpus |"
    Write-Host "| Resolution | $($res.CurrentHorizontalResolution)x$($res.CurrentVerticalResolution) @ $($res.CurrentRefreshRate) Hz |"
    Write-Host "| Alimentation | $onAc |"
    Write-Host "| Plan d'alimentation | $((& powercfg /getactivescheme) -replace '^.*:\s*','') |"
}

switch ($Action) {
    'On' {
        $prev = Get-ActiveScheme
        if ($prev) { Set-Content -Path $stateFile -Value $prev }
        $exists = (& powercfg /list) | Select-String -Pattern $highPerf
        if (-not $exists) { & powercfg -duplicatescheme $highPerf | Out-Null }
        & powercfg /setactive $highPerf
        & powercfg /change monitor-timeout-ac 0
        & powercfg /change standby-timeout-ac 0
        Write-Host "Plan Performances elevees active, veille et extinction ecran desactivees (secteur)."
        Write-Host "Branchez le chargeur, fermez les applications en arriere-plan, laissez refroidir au meme point de depart que sous Linux."
        Show-Info
    }
    'Off' {
        if (Test-Path $stateFile) {
            $prev = (Get-Content $stateFile | Select-Object -First 1).Trim()
            & powercfg /setactive $prev
            Write-Host "Plan d'alimentation precedent restaure : $prev"
        } else {
            Write-Host "Aucun plan precedent enregistre ; rien a restaurer."
        }
    }
    'Info' { Show-Info }
}
