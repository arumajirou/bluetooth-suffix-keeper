param(
  [string]$StorePath = "",
  [switch]$UseSystem
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir

if (-not $StorePath) {
  $StorePath = Join-Path $RepoRoot "data\devices.json"
}

if (-not (Test-Path $StorePath)) {
  throw "Store file not found: $StorePath"
}

$store = Get-Content -LiteralPath $StorePath -Raw | ConvertFrom-Json
$helper = Join-Path $ScriptDir "Invoke-BluetoothRename.ps1"

foreach ($d in $store.devices) {
  $mac = [string]$d.mac
  $desired = [string]$d.desiredName
  $base = [string]$d.baseName

  if (-not $mac -or -not $desired) {
    continue
  }

  Write-Host "=== Restore $mac => $desired ==="

  if ($UseSystem -and (Get-Command psexec -ErrorAction SilentlyContinue)) {
    & psexec -accepteula -s pwsh -NoProfile -ExecutionPolicy Bypass -File $helper -Mac $mac -NewName $desired -OldBaseName $base
  } else {
    & pwsh -NoProfile -ExecutionPolicy Bypass -File $helper -Mac $mac -NewName $desired -OldBaseName $base
  }
}
