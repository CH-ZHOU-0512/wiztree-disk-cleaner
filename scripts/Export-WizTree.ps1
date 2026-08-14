[CmdletBinding()]
param(
    [string]$WizTreePath,
    [string]$ScanPath = 'C:',
    [string]$OutputCsv,
    [switch]$NoAdmin
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($WizTreePath)) {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'WizTree\WizTree64.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'WizTree\WizTree.exe')
    )
    $command = Get-Command WizTree64.exe, WizTree.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { $candidates += $command.Source }
    $WizTreePath = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1
}

if (-not $WizTreePath -or -not (Test-Path -LiteralPath $WizTreePath -PathType Leaf)) {
    throw 'WizTree executable was not found. Pass -WizTreePath with the installed or portable executable path.'
}

if ([string]::IsNullOrWhiteSpace($OutputCsv)) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $OutputCsv = Join-Path (Get-Location) "wiztree-$stamp.csv"
}
$OutputCsv = [System.IO.Path]::GetFullPath($OutputCsv)
$outputParent = Split-Path -Parent $OutputCsv
if (-not (Test-Path -LiteralPath $outputParent)) {
    New-Item -ItemType Directory -Path $outputParent -Force | Out-Null
}

$adminValue = if ($NoAdmin) { 0 } else { 1 }
$arguments = @(
    $ScanPath,
    "/export=$OutputCsv",
    "/admin=$adminValue",
    '/exportfolders=1',
    '/exportfiles=1',
    '/sortby=2',
    '/exportUTCTime=1',
    '/exportdrivecapacity=1'
)

Write-Host "Exporting '$ScanPath' to '$OutputCsv'..."
& ([System.IO.Path]::GetFullPath($WizTreePath)) @arguments
if ($LASTEXITCODE -ne 0) {
    throw "WizTree exited with code $LASTEXITCODE."
}
if (-not (Test-Path -LiteralPath $OutputCsv -PathType Leaf)) {
    throw 'WizTree returned without creating the requested CSV file.'
}

Get-Item -LiteralPath $OutputCsv | Select-Object FullName, Length, LastWriteTimeUtc
