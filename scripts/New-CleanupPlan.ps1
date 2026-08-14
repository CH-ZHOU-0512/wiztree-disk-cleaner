[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ApprovalFile,
    [Parameter(Mandatory = $true)][string]$PlanFile
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'WizTreeCleaner.Common.ps1')

$approvalPath = [System.IO.Path]::GetFullPath($ApprovalFile)
if (-not (Test-Path -LiteralPath $approvalPath -PathType Leaf)) {
    throw "Approval file not found: $approvalPath"
}
$approval = Get-Content -Raw -LiteralPath $approvalPath | ConvertFrom-Json
if ([int]$approval.schema_version -ne 1) {
    throw 'Unsupported approval manifest schema_version.'
}

$allowedRoot = Get-CanonicalPath ([string]$approval.allowed_root)
$accepted = @()
$rejected = @()

foreach ($item in @($approval.items)) {
    if ($item.approved -ne $true) {
        $rejected += [pscustomobject]@{ path = [string]$item.path; reason = 'Item is not explicitly approved.' }
        continue
    }

    $tier = [int]$item.tier
    if ($tier -notin @(1, 2)) {
        $rejected += [pscustomobject]@{ path = [string]$item.path; reason = 'Only Tier 1 or Tier 2 can enter a cleanup plan.' }
        continue
    }

    $validation = Test-CleanupTarget -Path ([string]$item.path) -Action ([string]$item.action) -Tier $tier -AllowedRoot $allowedRoot
    if (-not $validation.valid) {
        $rejected += [pscustomobject]@{ path = [string]$item.path; reason = $validation.message }
        continue
    }

    $estimatedBytes = Get-SafePathBytes -Path $validation.canonical_path
    $accepted += [pscustomobject][ordered]@{
        canonical_path  = $validation.canonical_path
        action          = [string]$item.action
        tier            = $tier
        reason          = [string]$item.reason
        classification  = $validation.classification.id
        estimated_bytes = [int64]$estimatedBytes
    }
}

if ($rejected.Count -gt 0) {
    Write-Host 'Rejected cleanup items:' -ForegroundColor Yellow
    $rejected | Format-Table -AutoSize | Out-Host
    throw 'No plan was created because one or more approval items failed validation.'
}
if ($accepted.Count -eq 0) {
    throw 'No approved cleanup items were supplied.'
}

$planId = Get-CleanupPlanId -AllowedRoot $allowedRoot -Items $accepted
[int64]$estimatedTotal = 0
foreach ($entry in $accepted) { $estimatedTotal += [int64]$entry.estimated_bytes }

$plan = [ordered]@{
    schema_version       = 1
    generated_at_utc     = [DateTime]::UtcNow.ToString('o')
    source_approval_file = $approvalPath
    allowed_root         = $allowedRoot
    estimated_bytes      = $estimatedTotal
    plan_id              = $planId
    items                = $accepted
}
Write-Utf8File -Path $PlanFile -Content ($plan | ConvertTo-Json -Depth 8)

Write-Host 'Validated cleanup plan (dry run):' -ForegroundColor Cyan
$accepted | Select-Object canonical_path, action, tier, estimated_bytes | Format-Table -AutoSize | Out-Host
Write-Host "Estimated total: $(Format-ByteSize $estimatedTotal)"
Write-Host "Plan ID: $planId"
Write-Host "Plan file: $([System.IO.Path]::GetFullPath($PlanFile))"
Write-Host 'Nothing has been deleted. Show this plan ID to the user and obtain exact confirmation before execution.' -ForegroundColor Yellow
