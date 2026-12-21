<#
.SYNOPSIS
  Verifie l'empreinte SHA256 de l'ISO telechargee avant de la flasher.

.EXAMPLE
  .\Verify-Iso.ps1 -IsoPath .\hamzaos-1.0.0-1-amd64.iso -ChecksumFile .\SHA256SUMS
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$IsoPath,
    [Parameter(Mandatory = $true)][string]$ChecksumFile
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $IsoPath)) { throw "ISO introuvable : $IsoPath" }
if (-not (Test-Path $ChecksumFile)) { throw "Fichier SHA256SUMS introuvable : $ChecksumFile" }

$name = Split-Path $IsoPath -Leaf
$line = Get-Content $ChecksumFile | Where-Object { $_ -match [regex]::Escape($name) } | Select-Object -First 1
if (-not $line) { throw "Aucune ligne pour '$name' dans $ChecksumFile" }
$expected = ($line -split '\s+')[0].ToLower()

Write-Host "Calcul du SHA256 (2 a 3 Go, patientez)..."
$actual = (Get-FileHash -Algorithm SHA256 -Path $IsoPath).Hash.ToLower()

if ($actual -eq $expected) {
    Write-Host "OK : l'ISO est intacte ($actual)" -ForegroundColor Green
    exit 0
}
Write-Host "ECHEC : empreinte differente." -ForegroundColor Red
Write-Host "  attendue : $expected"
Write-Host "  calculee : $actual"
Write-Host "Retelechargez l'ISO (ne la flashez pas)."
exit 1
