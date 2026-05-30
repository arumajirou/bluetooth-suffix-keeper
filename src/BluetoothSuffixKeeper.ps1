$ErrorActionPreference = "Stop"

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
$StorePath = Join-Path $RepoRoot "data\devices.json"
$HelperPath = Join-Path $ScriptDir "Invoke-BluetoothRename.ps1"
$LogDir = Join-Path $RepoRoot "logs"

New-Item -ItemType Directory -Force -Path (Split-Path -Parent $StorePath) | Out-Null
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function New-EmptyStore {
  [pscustomobject]@{
    version = 1
    updatedAt = (Get-Date).ToString("s")
    devices = @()
  }
}

function Load-Store {
  if (Test-Path $StorePath) {
    try {
      $s = Get-Content -LiteralPath $StorePath -Raw | ConvertFrom-Json
      if (-not $s.devices) { $s.devices = @() }
      return $s
    } catch {
      [System.Windows.MessageBox]::Show("Failed to read store. A new store will be used.`n$($_.Exception.Message)", "Bluetooth Suffix Keeper") | Out-Null
    }
  }
  return New-EmptyStore
}

function Save-Store {
  param($Store)
  $Store.updatedAt = (Get-Date).ToString("s")
  $json = $Store | ConvertTo-Json -Depth 8
  [System.IO.File]::WriteAllText($StorePath, $json, [System.Text.UTF8Encoding]::new($true))
}

function Normalize-Mac {
  param([string]$Value)
  $chars = foreach ($c in $Value.ToCharArray()) {
    if ([Uri]::IsHexDigit($c)) { [string]$c }
  }
  return (($chars -join "").ToUpperInvariant())
}

function Strip-Suffix {
  param([string]$Name)
  if (-not $Name) { return "" }
  return ($Name -replace '_(yellow|green|red|blue|black|white)$', '')
}

function Extract-MacFromInstanceId {
  param([string]$InstanceId)
  $m = [regex]::Match($InstanceId, 'DEV_([0-9A-Fa-f]{12})')
  if ($m.Success) { return $m.Groups[1].Value.ToUpperInvariant() }
  return ""
}

function Get-CurrentBluetoothParents {
  Get-PnpDevice -PresentOnly |
    Where-Object {
      $_.Class -eq "Bluetooth" -and
      $_.InstanceId -match "BTHENUM\\DEV_([0-9A-Fa-f]{12})\\"
    } |
    ForEach-Object {
      $mac = Extract-MacFromInstanceId $_.InstanceId
      [pscustomobject]@{
        Status = $_.Status
        Mac = $mac
        CurrentName = $_.FriendlyName
        InstanceId = $_.InstanceId
      }
    } |
    Sort-Object CurrentName, Mac
}

function Get-GridRows {
  $store = Load-Store
  $savedByMac = @{}
  foreach ($d in $store.devices) {
    $savedByMac[(Normalize-Mac ([string]$d.mac))] = $d
  }

  $rows = New-Object System.Collections.ArrayList
  foreach ($c in Get-CurrentBluetoothParents) {
    $saved = $savedByMac[$c.Mac]
    $suffix = ""
    $desired = ""
    $base = Strip-Suffix $c.CurrentName
    $savedFlag = "No"
    if ($saved) {
      $suffix = [string]$saved.suffix
      $desired = [string]$saved.desiredName
      $base = [string]$saved.baseName
      $savedFlag = "Yes"
    }
    [void]$rows.Add([pscustomobject]@{
      Saved = $savedFlag
      Status = $c.Status
      Mac = $c.Mac
      CurrentName = $c.CurrentName
      BaseName = $base
      Suffix = $suffix
      DesiredName = $desired
      InstanceId = $c.InstanceId
    })
  }

  foreach ($d in $store.devices) {
    $mac = Normalize-Mac ([string]$d.mac)
    $exists = $false
    foreach ($r in $rows) { if ($r.Mac -eq $mac) { $exists = $true } }
    if (-not $exists) {
      [void]$rows.Add([pscustomobject]@{
        Saved = "SavedOnly"
        Status = "NotPresent"
        Mac = $mac
        CurrentName = ""
        BaseName = [string]$d.baseName
        Suffix = [string]$d.suffix
        DesiredName = [string]$d.desiredName
        InstanceId = ""
      })
    }
  }

  return $rows
}

$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Bluetooth Suffix Keeper" Height="720" Width="1100"
        WindowStartupLocation="CenterScreen">
  <Grid Margin="12">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="140"/>
    </Grid.RowDefinitions>

    <StackPanel Grid.Row="0" Orientation="Vertical" Margin="0,0,0,10">
      <TextBlock Text="Bluetooth Suffix Keeper" FontSize="24" FontWeight="Bold"/>
      <TextBlock Text="Save suffix mappings and restore lost Bluetooth display names." Margin="0,4,0,0"/>
      <TextBlock Name="StorePathText" Text="" Margin="0,4,0,0" Foreground="Gray"/>
    </StackPanel>

    <DataGrid Name="DeviceGrid" Grid.Row="1" AutoGenerateColumns="False" IsReadOnly="True"
              SelectionMode="Single" CanUserAddRows="False" Margin="0,0,0,10">
      <DataGrid.Columns>
        <DataGridTextColumn Header="Saved" Binding="{Binding Saved}" Width="80"/>
        <DataGridTextColumn Header="Status" Binding="{Binding Status}" Width="80"/>
        <DataGridTextColumn Header="MAC" Binding="{Binding Mac}" Width="140"/>
        <DataGridTextColumn Header="CurrentName" Binding="{Binding CurrentName}" Width="240"/>
        <DataGridTextColumn Header="BaseName" Binding="{Binding BaseName}" Width="210"/>
        <DataGridTextColumn Header="Suffix" Binding="{Binding Suffix}" Width="100"/>
        <DataGridTextColumn Header="DesiredName" Binding="{Binding DesiredName}" Width="260"/>
      </DataGrid.Columns>
    </DataGrid>

    <Grid Grid.Row="2" Margin="0,0,0,10">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="Auto"/>
        <ColumnDefinition Width="120"/>
        <ColumnDefinition Width="Auto"/>
        <ColumnDefinition Width="260"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>
      <TextBlock Grid.Column="0" Text="Suffix:" VerticalAlignment="Center" Margin="0,0,8,0"/>
      <TextBox Grid.Column="1" Name="SuffixBox" Text="blue" Margin="0,0,16,0"/>
      <TextBlock Grid.Column="2" Text="Desired name:" VerticalAlignment="Center" Margin="0,0,8,0"/>
      <TextBox Grid.Column="3" Name="DesiredNameBox" Text="" Margin="0,0,16,0"/>
      <StackPanel Grid.Column="4" Orientation="Horizontal" HorizontalAlignment="Right">
        <Button Name="RefreshButton" Content="Refresh" Width="90" Margin="4"/>
        <Button Name="SaveButton" Content="Save selected" Width="120" Margin="4"/>
        <Button Name="ApplyButton" Content="Apply selected" Width="120" Margin="4"/>
        <Button Name="RestoreAllButton" Content="Restore all" Width="100" Margin="4"/>
        <Button Name="OpenStoreButton" Content="Open store" Width="100" Margin="4"/>
      </StackPanel>
    </Grid>

    <TextBox Name="LogBox" Grid.Row="3" TextWrapping="Wrap" AcceptsReturn="True"
             VerticalScrollBarVisibility="Auto" IsReadOnly="True"/>
  </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader ([xml]$xaml)
$window = [Windows.Markup.XamlReader]::Load($reader)

$DeviceGrid = $window.FindName("DeviceGrid")
$StorePathText = $window.FindName("StorePathText")
$SuffixBox = $window.FindName("SuffixBox")
$DesiredNameBox = $window.FindName("DesiredNameBox")
$RefreshButton = $window.FindName("RefreshButton")
$SaveButton = $window.FindName("SaveButton")
$ApplyButton = $window.FindName("ApplyButton")
$RestoreAllButton = $window.FindName("RestoreAllButton")
$OpenStoreButton = $window.FindName("OpenStoreButton")
$LogBox = $window.FindName("LogBox")

$StorePathText.Text = "Store: $StorePath"

function Add-Log {
  param([string]$Text)
  $LogBox.AppendText("[$(Get-Date -Format HH:mm:ss)] $Text`r`n")
  $LogBox.ScrollToEnd()
}

function Refresh-Grid {
  $DeviceGrid.ItemsSource = @(Get-GridRows)
  Add-Log "Refreshed."
}

$DeviceGrid.Add_SelectionChanged({
  $row = $DeviceGrid.SelectedItem
  if ($row) {
    if ($row.Suffix) { $SuffixBox.Text = $row.Suffix }
    if ($row.DesiredName) {
      $DesiredNameBox.Text = $row.DesiredName
    } else {
      $suffix = $SuffixBox.Text.Trim().TrimStart("_")
      if ($suffix) {
        $DesiredNameBox.Text = "$($row.BaseName)_$suffix"
      }
    }
  }
})

$SuffixBox.Add_TextChanged({
  $row = $DeviceGrid.SelectedItem
  if ($row) {
    $suffix = $SuffixBox.Text.Trim().TrimStart("_")
    if ($suffix) { $DesiredNameBox.Text = "$($row.BaseName)_$suffix" }
  }
})

$RefreshButton.Add_Click({ Refresh-Grid })

$SaveButton.Add_Click({
  $row = $DeviceGrid.SelectedItem
  if (-not $row) {
    [System.Windows.MessageBox]::Show("Select a device first.", "Bluetooth Suffix Keeper") | Out-Null
    return
  }

  $suffix = $SuffixBox.Text.Trim().TrimStart("_")
  $desired = $DesiredNameBox.Text.Trim()
  if (-not $desired -and $suffix) { $desired = "$($row.BaseName)_$suffix" }
  if (-not $suffix -or -not $desired) {
    [System.Windows.MessageBox]::Show("Suffix and desired name are required.", "Bluetooth Suffix Keeper") | Out-Null
    return
  }

  $store = Load-Store
  $devices = @($store.devices | Where-Object { (Normalize-Mac ([string]$_.mac)) -ne $row.Mac })
  $devices += [pscustomobject]@{
    mac = $row.Mac
    baseName = $row.BaseName
    suffix = $suffix
    desiredName = $desired
    notes = ""
  }
  $store.devices = @($devices | Sort-Object suffix, mac)
  Save-Store $store
  Add-Log "Saved: $($row.Mac) => $desired"
  Refresh-Grid
})

function Invoke-RenameForRow {
  param($row)

  if (-not $row -or -not $row.Mac -or -not $row.DesiredName) {
    throw "No selected/saved mapping."
  }

  $log = Join-Path $LogDir ("rename_" + $row.Mac + "_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".log")
  Add-Log "Apply: $($row.Mac) => $($row.DesiredName)"
  Add-Log "Log: $log"

  $psexec = Get-Command psexec -ErrorAction SilentlyContinue
  if ($psexec) {
    $args = @(
      "-accepteula", "-s", "pwsh", "-NoProfile", "-ExecutionPolicy", "Bypass",
      "-File", $HelperPath,
      "-Mac", $row.Mac,
      "-NewName", $row.DesiredName,
      "-OldBaseName", $row.BaseName
    )
    $output = & $psexec.Source @args 2>&1
  } else {
    $output = & pwsh -NoProfile -ExecutionPolicy Bypass -File $HelperPath -Mac $row.Mac -NewName $row.DesiredName -OldBaseName $row.BaseName 2>&1
  }

  $output | Out-File -LiteralPath $log -Encoding UTF8
  Add-Log (($output | Select-Object -Last 12) -join "`r`n")
}

$ApplyButton.Add_Click({
  try {
    $row = $DeviceGrid.SelectedItem
    Invoke-RenameForRow $row
    Refresh-Grid
  } catch {
    Add-Log "ERROR: $($_.Exception.Message)"
    [System.Windows.MessageBox]::Show($_.Exception.Message, "Bluetooth Suffix Keeper") | Out-Null
  }
})

$RestoreAllButton.Add_Click({
  try {
    $store = Load-Store
    foreach ($d in $store.devices) {
      $row = [pscustomobject]@{
        Mac = Normalize-Mac ([string]$d.mac)
        BaseName = [string]$d.baseName
        DesiredName = [string]$d.desiredName
      }
      Invoke-RenameForRow $row
    }
    Refresh-Grid
  } catch {
    Add-Log "ERROR: $($_.Exception.Message)"
    [System.Windows.MessageBox]::Show($_.Exception.Message, "Bluetooth Suffix Keeper") | Out-Null
  }
})

$OpenStoreButton.Add_Click({
  explorer.exe "/select,$StorePath"
})

Refresh-Grid
[void]$window.ShowDialog()
