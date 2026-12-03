# Writes this PC's counter.json for the counter-only installer (installer-counter.nsh), which carries no backend
# to do it. Sets the counter code and the Main PC's address; printer settings already in the file are kept.
#   powershell -NoProfile -ExecutionPolicy Bypass -File write-counter.ps1 -Code C02 -ApiUrl http://192.168.1.10:5000/api/v1
# Prints one line. Exit code 1 (with the reason) on a bad code or address, so the installer can show it.
param(
    [Parameter(Mandatory = $true)][string]$Code,
    [Parameter(Mandatory = $true)][string]$ApiUrl,
    # Only for testing: the installed app always reads %ProgramData%\LiteRetailer\counter.json.
    [string]$Path = (Join-Path $env:ProgramData 'LiteRetailer\counter.json')
)
$ErrorActionPreference = 'Stop'
try {
    $Code = $Code.Trim().ToUpper()
    $ApiUrl = $ApiUrl.Trim().TrimEnd('/')
    if ($Code -notmatch '^C\d{2,3}$') { throw "Bad counter code: $Code" }
    if ($ApiUrl -notmatch '^https?://[^\s/]+(:\d+)?/api/v1$') { throw "Bad server address: $ApiUrl" }

    # Same defaults as the app (frontend/electron/config/counterConfig.ts), then whatever the file already has.
    $config = [ordered]@{
        counterCode   = 'C01'
        apiUrl        = 'http://localhost:5000/api/v1'
        printerName   = ''
        autoPrint     = $true
        drawerEnabled = $true
    }
    if (Test-Path $Path) {
        try {
            (Get-Content $Path -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $config[$_.Name] = $_.Value }
        } catch {
            # unreadable file: start again from the defaults
        }
    }
    $config.counterCode = $Code
    $config.apiUrl = $ApiUrl

    New-Item -ItemType Directory -Force (Split-Path $Path) | Out-Null
    # UTF-8 without a byte-order mark: the app's JSON.parse would fail on one.
    [IO.File]::WriteAllText($Path, ($config | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
    Write-Output "Counter $Code -> $ApiUrl ($Path)"
} catch {
    Write-Output $_.Exception.Message
    exit 1
}
