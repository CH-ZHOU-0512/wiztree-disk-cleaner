[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$PlanFile,
    [string]$ConfirmPlanId,
    [switch]$Execute,
    [string]$AuditLog,
    [string]$ResultFile,
    [string]$ReportPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'WizTreeCleaner.Common.ps1')

$planPath = [System.IO.Path]::GetFullPath($PlanFile)
if (-not (Test-Path -LiteralPath $planPath -PathType Leaf)) { throw "Plan file not found: $planPath" }
$plan = Get-Content -Raw -LiteralPath $planPath | ConvertFrom-Json
if ([int]$plan.schema_version -ne 1) { throw 'Unsupported cleanup plan schema_version.' }

$items = @($plan.items)
$computedId = Get-CleanupPlanId -AllowedRoot ([string]$plan.allowed_root) -Items $items
if (-not [string]::Equals($computedId, [string]$plan.plan_id, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'Plan integrity validation failed. Create a new plan.'
}

foreach ($item in $items) {
    $validation = Test-CleanupTarget -Path ([string]$item.canonical_path) -Action ([string]$item.action) -Tier ([int]$item.tier) -AllowedRoot ([string]$plan.allowed_root)
    if (-not $validation.valid) { throw "Target revalidation failed for '$($item.canonical_path)': $($validation.message)" }
}

Write-Host "Plan ID: $computedId"
Write-Host "Targets: $($items.Count)"
Write-Host "Estimated bytes: $(Format-ByteSize ([int64]$plan.estimated_bytes))"

if (-not $Execute) {
    Write-Host 'Dry run only. Nothing was deleted. Pass -Execute and -ConfirmPlanId after the user confirms this exact plan ID.' -ForegroundColor Yellow
    return
}
if ([string]::IsNullOrWhiteSpace($ConfirmPlanId) -or -not [string]::Equals($ConfirmPlanId, $computedId, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'The supplied confirmation does not match the validated plan_id.'
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$planDirectory = Split-Path -Parent $planPath
if ([string]::IsNullOrWhiteSpace($AuditLog)) { $AuditLog = Join-Path $planDirectory "cleanup-log-$stamp.jsonl" }
if ([string]::IsNullOrWhiteSpace($ResultFile)) { $ResultFile = Join-Path $planDirectory "cleanup-result-$stamp.json" }
$AuditLog = [System.IO.Path]::GetFullPath($AuditLog)

$utf8 = New-Object System.Text.UTF8Encoding($false)
function Write-AuditEvent {
    param([string]$Path, [string]$Action, [string]$Status, [string]$Message)
    $event = [ordered]@{
        timestamp_utc = [DateTime]::UtcNow.ToString('o')
        plan_id       = $computedId
        path          = $Path
        action        = $Action
        status        = $Status
        message       = $Message
    } | ConvertTo-Json -Compress
    [System.IO.File]::AppendAllText($AuditLog, $event + [Environment]::NewLine, $utf8)
}

$successes = 0
$skips = 0
$failures = 0

function Remove-SafeItemTree {
    param(
        [Parameter(Mandatory = $true)][string]$ItemPath,
        [Parameter(Mandatory = $true)][string]$BoundaryRoot,
        [Parameter(Mandatory = $true)][string]$AllowedRoot
    )

    $canonical = Get-CanonicalPath $ItemPath
    if (-not (Test-PathInsideRoot -Path $canonical -Root $BoundaryRoot)) {
        throw "Recursive item escaped approved cleanup root: $canonical"
    }
    if (-not (Test-PathInsideRoot -Path $canonical -Root $AllowedRoot)) {
        throw "Recursive item escaped allowed root: $canonical"
    }

    try {
        $node = Get-Item -Force -LiteralPath $canonical -ErrorAction Stop
        if (($node.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            $script:skips++
            Write-AuditEvent -Path $canonical -Action 'skip_reparse_point' -Status 'skipped' -Message 'Reparse points are never traversed or deleted.'
            return
        }
        if ($node.PSIsContainer) {
            foreach ($child in @(Get-ChildItem -Force -LiteralPath $canonical -ErrorAction Stop)) {
                Remove-SafeItemTree -ItemPath $child.FullName -BoundaryRoot $BoundaryRoot -AllowedRoot $AllowedRoot
            }
        }
        Remove-Item -Force -LiteralPath $canonical -ErrorAction Stop
        $script:successes++
        Write-AuditEvent -Path $canonical -Action 'delete' -Status 'success' -Message 'Deleted.'
    }
    catch {
        $script:failures++
        Write-AuditEvent -Path $canonical -Action 'delete' -Status 'failed' -Message $_.Exception.Message
    }
}

$driveInfo = New-Object System.IO.DriveInfo([System.IO.Path]::GetPathRoot([string]$plan.allowed_root))
[int64]$freeBefore = $driveInfo.AvailableFreeSpace

foreach ($item in $items) {
    $target = Get-CanonicalPath ([string]$item.canonical_path)
    if ([string]$item.action -eq 'delete_file') {
        try {
            Remove-Item -Force -LiteralPath $target -ErrorAction Stop
            $successes++
            Write-AuditEvent -Path $target -Action 'delete_file' -Status 'success' -Message 'Deleted approved file.'
        }
        catch {
            $failures++
            Write-AuditEvent -Path $target -Action 'delete_file' -Status 'failed' -Message $_.Exception.Message
        }
    }
    elseif ([string]$item.action -eq 'clear_directory_contents') {
        foreach ($child in @(Get-ChildItem -Force -LiteralPath $target -ErrorAction SilentlyContinue)) {
            Remove-SafeItemTree -ItemPath $child.FullName -BoundaryRoot $target -AllowedRoot ([string]$plan.allowed_root)
        }
        Write-AuditEvent -Path $target -Action 'clear_directory_contents' -Status 'complete' -Message 'Finished processing approved directory contents; root directory preserved.'
    }
}

$driveInfo = New-Object System.IO.DriveInfo([System.IO.Path]::GetPathRoot([string]$plan.allowed_root))
[int64]$freeAfter = $driveInfo.AvailableFreeSpace
[int64]$observedChange = $freeAfter - $freeBefore

$result = [ordered]@{
    schema_version                 = 1
    executed_at_utc               = [DateTime]::UtcNow.ToString('o')
    plan_id                       = $computedId
    estimated_bytes               = [int64]$plan.estimated_bytes
    free_space_before             = $freeBefore
    free_space_after              = $freeAfter
    observed_free_space_change    = $observedChange
    successes                     = $successes
    skips                         = $skips
    failures                      = $failures
    audit_log                     = $AuditLog
}
Write-Utf8File -Path $ResultFile -Content ($result | ConvertTo-Json -Depth 6)

if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
    $reportFullPath = [System.IO.Path]::GetFullPath($ReportPath)
    if (Test-Path -LiteralPath $reportFullPath -PathType Leaf) {
        $entryLines = @(
            '',
            "### Cleanup execution $([DateTime]::UtcNow.ToString('u'))",
            '',
            "- Plan ID: $computedId",
            "- Estimated bytes: $([int64]$plan.estimated_bytes)",
            "- Observed free-space change: $observedChange",
            "- Successes / skips / failures: $successes / $skips / $failures",
            "- Audit log: $AuditLog"
        )
        $entry = $entryLines -join [Environment]::NewLine
        [System.IO.File]::AppendAllText($reportFullPath, $entry, $utf8)
    }
}

$result | Format-List | Out-Host
if ($failures -gt 0) { exit 2 }
