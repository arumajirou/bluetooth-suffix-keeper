param(
  [Parameter(Mandatory=$true)][string]$Mac,
  [Parameter(Mandatory=$true)][string]$NewName,
  [string]$OldBaseName = ""
)

$ErrorActionPreference = "Stop"

function Normalize-Mac {
  param([string]$Value)
  $chars = foreach ($c in $Value.ToCharArray()) {
    if ([Uri]::IsHexDigit($c)) { [string]$c }
  }
  return (($chars -join "").ToUpperInvariant())
}

function Get-ReversedMacLower {
  param([string]$Mac)
  $pairs = @()
  for ($i = 0; $i -lt 12; $i += 2) {
    $pairs += $Mac.Substring($i, 2).ToLowerInvariant()
  }
  [array]::Reverse($pairs)
  return ($pairs -join "")
}

$Mac = Normalize-Mac $Mac
if ($Mac.Length -ne 12) {
  throw "Invalid MAC: $Mac"
}

$MacLower = $Mac.ToLowerInvariant()
$MacRev = Get-ReversedMacLower $Mac

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
$CsPath = Join-Path $ScriptDir "BluetoothRenameApi.cs"
$BackupRoot = Join-Path $RepoRoot "backups"
$LogRoot = Join-Path $RepoRoot "logs"

New-Item -ItemType Directory -Force -Path $BackupRoot | Out-Null
New-Item -ItemType Directory -Force -Path $LogRoot | Out-Null

$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$BackupDir = Join-Path $BackupRoot "rename_backup_$Stamp"
New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null

Write-Host "=== Bluetooth Suffix Keeper Rename ==="
Write-Host "MAC     : $Mac"
Write-Host "MAC rev : $MacRev"
Write-Host "NewName : $NewName"
Write-Host "Backup  : $BackupDir"

reg export "HKLM\SYSTEM\CurrentControlSet\Enum\BTHENUM" (Join-Path $BackupDir "BTHENUM.reg") /y | Out-Null
reg export "HKLM\SYSTEM\CurrentControlSet\Services\BTHPORT\Parameters\Devices" (Join-Path $BackupDir "BTHPORT_Devices.reg") /y | Out-Null
reg export "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices" (Join-Path $BackupDir "MMDevices.reg") /y | Out-Null

Add-Type -LiteralPath $CsPath -ErrorAction SilentlyContinue

Write-Host "1) Bluetooth local cache"
$result = [BluetoothRenameApi]::UpdateBluetoothRecordName($Mac, $NewName)
Write-Host "BluetoothUpdateDeviceRecord result: $result"

Write-Host "2) BTHPORT cache"
$bthRoot = "HKLM:\SYSTEM\CurrentControlSet\Services\BTHPORT\Parameters\Devices"
if (Test-Path $bthRoot) {
  Get-ChildItem $bthRoot -ErrorAction SilentlyContinue |
    Where-Object {
      $_.PSChildName.ToLowerInvariant() -eq $MacLower -or
      $_.PSChildName.ToLowerInvariant() -eq $MacRev
    } |
    ForEach-Object {
      Write-Host "Patch BTHPORT:" $_.Name
      $oldRaw = $_.GetValue("Name")
      if ($oldRaw -is [byte[]] -and (($oldRaw.Length % 2) -eq 0)) {
        $bytes = [System.Text.Encoding]::Unicode.GetBytes($NewName + [char]0)
      } else {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($NewName)
      }
      Set-ItemProperty -Path $_.PSPath -Name "Name" -Value ([byte[]]$bytes)
    }
}

Write-Host "3) PnP parent FriendlyName"
$parent = Get-PnpDevice |
  Where-Object {
    $_.Class -eq "Bluetooth" -and (
      $_.InstanceId.ToUpperInvariant().Contains("DEV_$Mac") -or
      $_.InstanceId.ToUpperInvariant().Contains("BLUETOOTHDEVICE_$Mac")
    )
  } |
  Select-Object -First 1

if (-not $parent) {
  throw "Parent Bluetooth device not found: $Mac"
}

$parent | Format-List Status, Class, FriendlyName, InstanceId
[PnpFriendlyNameApi]::SetFriendlyName($parent.InstanceId, $NewName)

Write-Host "4) BTHENUM FriendlyName by MAC"
$enumRoot = "HKLM:\SYSTEM\CurrentControlSet\Enum\BTHENUM"
Get-ChildItem -Path $enumRoot -Recurse -ErrorAction SilentlyContinue |
  Where-Object {
    $_.Name.ToUpperInvariant().Contains($Mac) -or
    $_.Name.ToUpperInvariant().Contains("BLUETOOTHDEVICE_$Mac")
  } |
  ForEach-Object {
    try {
      if ($_.GetValueNames() -contains "FriendlyName") {
        Set-ItemProperty -Path $_.PSPath -Name "FriendlyName" -Value $NewName
      }
    } catch {
      Write-Warning $_.Exception.Message
    }
  }

Write-Host "5) AudioEndpoint FriendlyName best-effort"
if ($OldBaseName -and $OldBaseName.Trim().Length -gt 0) {
  Get-PnpDevice -PresentOnly |
    Where-Object {
      $_.Class -eq "AudioEndpoint" -and
      $_.FriendlyName -like "*$OldBaseName*" -and
      $_.FriendlyName -notmatch "_yellow|_green|_red|_blue|_black|_white"
    } |
    ForEach-Object {
      $epNewName = $_.FriendlyName.Replace($OldBaseName, $NewName)
      try {
        Write-Host "Patch AudioEndpoint:" $_.FriendlyName "=>" $epNewName
        [PnpFriendlyNameApi]::SetFriendlyName($_.InstanceId, $epNewName)
      } catch {
        Write-Warning $_.Exception.Message
      }
    }
}

Write-Host "6) Restart and rescan"
pnputil /restart-device "$($parent.InstanceId)"
pnputil /scan-devices
Start-Sleep -Seconds 2

Write-Host "7) Patch parent again"
[PnpFriendlyNameApi]::SetFriendlyName($parent.InstanceId, $NewName)

Stop-Process -Name "SystemSettings" -Force -ErrorAction SilentlyContinue
Stop-Process -Name "ShellExperienceHost" -Force -ErrorAction SilentlyContinue
Stop-Process -Name "StartMenuExperienceHost" -Force -ErrorAction SilentlyContinue

Write-Host "Done"
