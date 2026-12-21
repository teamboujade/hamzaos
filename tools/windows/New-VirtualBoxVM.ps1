<#
.SYNOPSIS
  Cree la machine virtuelle VirtualBox de test pour HamzaOS (4 vCPU, RAM configurable, 3D active).

.EXAMPLE
  .\New-VirtualBoxVM.ps1 -IsoPath C:\Users\moi\Downloads\hamzaos-1.0.0-1-amd64.iso
  .\New-VirtualBoxVM.ps1 -IsoPath .\hamzaos.iso -Firmware bios -RamMb 8192

.NOTES
  Teste avec VirtualBox 7.x. Aucun disque virtuel n'est cree : HamzaOS est un systeme Live (RAM).
  Pour le test UEFI, laissez -Firmware efi (par defaut). Secure Boot n'est pas active dans la VM.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$IsoPath,
    [string]$VmName = 'HamzaOS-Test',
    [int]$RamMb = 6144,
    [int]$Cpus = 4,
    [ValidateSet('efi', 'bios')][string]$Firmware = 'efi'
)

$ErrorActionPreference = 'Stop'

$vbox = Join-Path $env:ProgramFiles 'Oracle\VirtualBox\VBoxManage.exe'
if (-not (Test-Path $vbox)) { throw "VBoxManage.exe introuvable : installez VirtualBox 7.x (https://www.virtualbox.org)." }
if (-not (Test-Path $IsoPath)) { throw "ISO introuvable : $IsoPath" }
$iso = (Resolve-Path $IsoPath).Path

function Invoke-Vbox {
    param([string[]]$VboxArgs)
    & $vbox $VboxArgs
    if ($LASTEXITCODE -ne 0) { throw "VBoxManage a echoue : $($VboxArgs -join ' ')" }
}

$existing = & $vbox list vms | Select-String -SimpleMatch "`"$VmName`""
if ($existing) { throw "La VM '$VmName' existe deja. Supprimez-la (VBoxManage unregistervm $VmName --delete) ou changez -VmName." }

Invoke-Vbox @('createvm', '--name', $VmName, '--ostype', 'Debian_64', '--register')
Invoke-Vbox @('modifyvm', $VmName,
    '--memory', "$RamMb", '--cpus', "$Cpus", '--ioapic', 'on', '--firmware', $Firmware,
    '--graphicscontroller', 'vmsvga', '--vram', '128', '--accelerate3d', 'on',
    '--boot1', 'dvd', '--boot2', 'none', '--boot3', 'none', '--boot4', 'none',
    '--nic1', 'nat', '--mouse', 'usbtablet', '--clipboard-mode', 'bidirectional', '--rtcuseutc', 'off')
Invoke-Vbox @('storagectl', $VmName, '--name', 'SATA', '--add', 'sata', '--controller', 'IntelAhci', '--portcount', '2')
Invoke-Vbox @('storageattach', $VmName, '--storagectl', 'SATA', '--port', '0', '--device', '0', '--type', 'dvddrive', '--medium', $iso)

Write-Host ""
Write-Host "VM '$VmName' creee : $RamMb Mo de RAM, $Cpus vCPU, firmware $Firmware, 3D active, ISO attachee."
Write-Host "Demarrer : VBoxManage startvm $VmName   (ou le bouton Demarrer de VirtualBox)"
Write-Host "Une fois dans HamzaOS : ouvrez un terminal et lancez  hamza-selftest"
