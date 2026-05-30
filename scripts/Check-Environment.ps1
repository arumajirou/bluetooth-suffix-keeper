$ErrorActionPreference = "Stop"

$RepoRoot = "C:\Users\tajim\Documents\BluetoothSuffixKeeper"
New-Item -ItemType Directory -Force -Path $RepoRoot | Out-Null

Write-Host "PowerShell:"
$PSVersionTable.PSVersion

Write-Host "Git:"
git --version

Write-Host "GitHub CLI:"
gh --version

Write-Host "PsExec:"
Get-Command psexec -ErrorAction SilentlyContinue | Format-List Source

Write-Host "Run:"
Write-Host "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File `"$RepoRoot\src\BluetoothSuffixKeeper.ps1`""
