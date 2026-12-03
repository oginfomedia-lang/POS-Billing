# Builds LiteRetail-Setup-Guide.pdf from LiteRetail-Setup-Guide.html with Edge (or Chrome) in headless mode,
# then copies it to the licence server (emailed after each purchase) and the website (Download page),
# when those folders sit next to this repo.
#   powershell -ExecutionPolicy Bypass -File documentation\setup-guide\build.ps1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$html = Join-Path $here 'LiteRetail-Setup-Guide.html'
$pdf = Join-Path $here 'LiteRetail-Setup-Guide.pdf'

$browser = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Google\Chrome\Application\chrome.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser) { throw 'Microsoft Edge or Google Chrome is needed to make the PDF.' }

if (Test-Path $pdf) { Remove-Item $pdf }
$profileDir = Join-Path $env:TEMP 'literetail-guide-browser'
$url = 'file:///' + ($html -replace '\\', '/')
$proc = Start-Process -FilePath $browser -PassThru -Wait -WindowStyle Hidden -ArgumentList @(
    '--headless=new', '--disable-gpu', "--user-data-dir=`"$profileDir`"", '--no-pdf-header-footer',
    "--print-to-pdf=`"$pdf`"", "`"$url`"")
if (-not (Test-Path $pdf)) { throw "The browser did not make the PDF (exit code $($proc.ExitCode))." }
$sizeKb = [math]::Round((Get-Item $pdf).Length / 1KB)
Write-Host "Made $pdf ($sizeKb KB)"

$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $here))   # folder holding all the repos
foreach ($target in @(
        (Join-Path $root 'Licence-Generator-POS\license-admin\assets'),
        (Join-Path $root 'literetail-web\public'))) {
    if (Test-Path $target) {
        Copy-Item $pdf (Join-Path $target 'LiteRetail-Setup-Guide.pdf') -Force
        Write-Host "Copied to $target"
    }
}
