# Bluetooth Suffix Keeper

Windows Bluetooth device suffix manager.

Purpose:
- Save Bluetooth device suffix mappings in a visible JSON file.
- Restore names such as `soundcore V20i_yellow`, `soundcore V20i_green`, `soundcore V20i_red`, `soundcore V20i_blue` when Windows loses the suffix.
- Use a small UI, but perform the actual rename with CLI helper scripts.

## Store location

Default store:

```text
C:\Users\tajim\Documents\BluetoothSuffixKeeper\data\devices.json
```

## Run UI

Use Windows PowerShell 5.1 for WPF UI:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "C:\Users\tajim\Documents\BluetoothSuffixKeeper\src\BluetoothSuffixKeeper.ps1"
```

## Apply saved names from CLI

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File "C:\Users\tajim\Documents\BluetoothSuffixKeeper\src\Restore-BluetoothSuffixes.ps1"
```

## Push to GitHub

```powershell
cd "C:\Users\tajim\Documents\BluetoothSuffixKeeper"
git init
git add .
git commit -m "feat: add bluetooth suffix keeper"
gh repo create bluetooth-suffix-keeper --private --source . --remote origin --push
```
