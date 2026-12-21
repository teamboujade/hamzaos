<#
.SYNOPSIS
  Releve la fiche materielle du PC (a coller dans la section 1 du prompt ou dans une issue) et verifie
  les points a risque avant de demarrer Linux depuis une cle USB : Secure Boot, BitLocker, demarrage rapide.

.DESCRIPTION
  Lecture seule : ne modifie rien. Ecrit un fichier Markdown sur le Bureau et l'affiche.
  Lancer dans PowerShell (de preference en administrateur pour l'etat BitLocker) :
    powershell -ExecutionPolicy Bypass -File .\Collect-HardwareInfo.ps1
#>
[CmdletBinding()]
param(
    [string]$OutFile = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'fiche-materielle-hamzaos.md')
)

$ErrorActionPreference = 'SilentlyContinue'

function Get-OrDefault {
    param($Value, [string]$Default = 'inconnu')
    if ($null -eq $Value -or "$Value".Trim() -eq '') { return $Default }
    return "$Value".Trim()
}

$cs    = Get-CimInstance Win32_ComputerSystem
$bios  = Get-CimInstance Win32_BIOS
$cpu   = Get-CimInstance Win32_Processor | Select-Object -First 1
$os    = Get-CimInstance Win32_OperatingSystem
$gpus  = @(Get-CimInstance Win32_VideoController)
$mem   = @(Get-CimInstance Win32_PhysicalMemory)
$disks = @(Get-CimInstance Win32_DiskDrive)
$batt  = Get-CimInstance Win32_Battery

$biosYear = ''
if ($bios.ReleaseDate) { $biosYear = $bios.ReleaseDate.Year }

# Firmware : 1 = BIOS Legacy, 2 = UEFI
$fwType = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control' -Name PEFirmwareType).PEFirmwareType
$firmware = 'inconnu'
if ($fwType -eq 2) { $firmware = 'UEFI' }
if ($fwType -eq 1) { $firmware = 'BIOS Legacy' }

$secureBoot = 'inconnu (Windows en BIOS Legacy ou droits insuffisants)'
try {
    $sb = Confirm-SecureBootUEFI -ErrorAction Stop
    if ($sb) { $secureBoot = 'ACTIVE' } else { $secureBoot = 'desactive' }
} catch { }

$fastStartup = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled).HiberbootEnabled
$fastText = 'inconnu'
if ($fastStartup -eq 1) { $fastText = 'ACTIVE (a desactiver avant de monter les disques Windows depuis Linux)' }
if ($fastStartup -eq 0) { $fastText = 'desactive' }

$bitlocker = 'inconnu (relancer en administrateur)'
$bl = Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction SilentlyContinue
if ($bl) {
    $bitlocker = "$($bl.ProtectionStatus) / $($bl.VolumeStatus)"
} else {
    $line = (& manage-bde -status $env:SystemDrive 2>$null | Select-String -Pattern 'Protection Status|Etat de la protection|Etat de protection' | Select-Object -First 1)
    if ($line) { $bitlocker = $line.ToString().Trim() }
}

$ramGb = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
$ramType = ''
if ($mem.Count -gt 0) {
    $smbios = $mem[0].SMBIOSMemoryType
    $map = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 34 = 'DDR5' }
    if ($map.ContainsKey([int]$smbios)) { $ramType = $map[[int]$smbios] }
    $speed = $mem[0].ConfiguredClockSpeed
    if (-not $speed) { $speed = $mem[0].Speed }
    $ramType = "$ramType $speed MHz, $($mem.Count) barrette(s)"
}

$physDisks = @(Get-PhysicalDisk)
$diskLines = foreach ($d in $disks) {
    $kind = ($physDisks | Where-Object { $_.FriendlyName -eq $d.Model } | Select-Object -First 1).MediaType
    "$($d.Model) - $([math]::Round($d.Size / 1GB)) Go - $(Get-OrDefault $kind 'type inconnu') - bus $($d.InterfaceType)"
}

$gpuLines = foreach ($g in $gpus) {
    $ids = ''
    if ($g.PNPDeviceID -match 'VEN_([0-9A-F]{4})&DEV_([0-9A-F]{4})') { $ids = " [PCI $($Matches[1].ToLower()):$($Matches[2].ToLower())]" }
    "$($g.Name)$ids - pilote $($g.DriverVersion) - $($g.CurrentHorizontalResolution)x$($g.CurrentVerticalResolution) @ $($g.CurrentRefreshRate) Hz"
}

$nets = @(Get-CimInstance Win32_NetworkAdapter | Where-Object { $_.PhysicalAdapter -eq $true -and ($_.PNPDeviceID -like 'PCI*' -or $_.PNPDeviceID -like 'USB*') })
$netLines = foreach ($n in $nets) {
    $ids = ''
    if ($n.PNPDeviceID -match 'VEN_([0-9A-F]{4})&DEV_([0-9A-F]{4})') { $ids = " [PCI $($Matches[1].ToLower()):$($Matches[2].ToLower())]" }
    elseif ($n.PNPDeviceID -match 'VID_([0-9A-F]{4})&PID_([0-9A-F]{4})') { $ids = " [USB $($Matches[1].ToLower()):$($Matches[2].ToLower())]" }
    "$($n.Name)$ids"
}

$laptop = 'non (batterie absente)'
if ($batt) { $laptop = 'oui (batterie presente)' }

$md = @"
# Fiche materielle (genere le $(Get-Date -Format 'yyyy-MM-dd HH:mm'))

| Composant | Valeur |
|---|---|
| Modele / Annee | $(Get-OrDefault $cs.Manufacturer) $(Get-OrDefault $cs.Model) - BIOS $(Get-OrDefault $bios.SMBIOSBIOSVersion) ($(Get-OrDefault $biosYear)) |
| CPU | $(Get-OrDefault $cpu.Name) - $($cpu.NumberOfCores) coeurs / $($cpu.NumberOfLogicalProcessors) threads |
| RAM | $ramGb Go - $(Get-OrDefault $ramType) |
| Stockage interne | $($diskLines -join ' ; ') |
| GPU (iGPU + dGPU) | $($gpuLines -join ' ; ') |
| Firmware / Secure Boot | $firmware / Secure Boot : $secureBoot |
| Wi-Fi / Ethernet | $($netLines -join ' ; ') |
| OS a preserver | $(Get-OrDefault $os.Caption) build $(Get-OrDefault $os.BuildNumber) |
| Portable | $laptop |

## Points a risque avant de booter une cle USB

- BitLocker sur $($env:SystemDrive) : $bitlocker
  Sauvegardez la cle de recuperation (https://aka.ms/myrecoverykey) AVANT de modifier Secure Boot dans le BIOS.
- Demarrage rapide Windows : $fastText
- Secure Boot : $secureBoot (le profil par defaut de HamzaOS, Intel, n'a pas de module a signer ; seul le profil nvidia exige de desactiver Secure Boot)
"@

Set-Content -Path $OutFile -Value $md -Encoding UTF8
Write-Host $md
Write-Host ""
Write-Host "Fiche enregistree : $OutFile"
