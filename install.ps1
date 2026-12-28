param(
    [Parameter(Mandatory = $true)]
    [string]$Runner,

    [switch]$Force
)

# Installs the Bang-Mod package into a Vodka Continued folder.
#   .\install.ps1 -Runner "F:\Games\VODKA"
# The runner folder is the one that holds vodka-continued.exe.

$ErrorActionPreference = 'Stop'

$source = Join-Path $PSScriptRoot 'packages\bang_mod'
if (-not (Test-Path -LiteralPath $source)) {
    throw "Package folder not found: $source"
}
if (-not (Test-Path -LiteralPath $Runner)) {
    throw "Runner folder not found: $Runner"
}

$exe = Join-Path $Runner 'vodka-continued.exe'
if (-not (Test-Path -LiteralPath $exe)) {
    Write-Warning "vodka-continued.exe is not in $Runner - point -Runner at the folder that holds it."
}

if (-not (Test-Path -LiteralPath (Join-Path $Runner 'vise_core.dll'))) {
    Write-Warning "VISE was not found in $Runner (no vise_core.dll). Install VISE first: the Vodka Continued launcher downloads it, or use the VISE installer from https://github.com/letilav0/VISE/releases"
}

$packages = Join-Path $Runner 'packages'
$dest = Join-Path $packages 'bang_mod'

New-Item -ItemType Directory -Path $packages -Force | Out-Null

if ((Test-Path -LiteralPath $dest) -and -not $Force) {
    throw "$dest already exists. Re-run with -Force to replace it."
}

if (Test-Path -LiteralPath $dest) {
    Remove-Item -LiteralPath $dest -Recurse -Force
}

Copy-Item -LiteralPath $source -Destination $dest -Recurse -Force

Write-Host "Bang-Mod installed to $dest"
Write-Host "Start vodka-continued-launcher.exe, open Mods, and make sure the Bang-Mod package is switched on."
