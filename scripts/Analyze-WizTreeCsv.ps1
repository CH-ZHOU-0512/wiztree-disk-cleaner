[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$CsvPath,
    [Parameter(Mandatory = $true)][string]$OutputDirectory,
    [ValidateRange(5, 500)][int]$TopFiles = 50,
    [ValidateRange(5, 500)][int]$TopFolders = 50
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'WizTreeCleaner.Common.ps1')

$csvFullPath = [System.IO.Path]::GetFullPath($CsvPath)
if (-not (Test-Path -LiteralPath $csvFullPath -PathType Leaf)) { throw "CSV file not found: $csvFullPath" }
$outputFullPath = [System.IO.Path]::GetFullPath($OutputDirectory)
if (-not (Test-Path -LiteralPath $outputFullPath)) {
    New-Item -ItemType Directory -Path $outputFullPath -Force | Out-Null
}

$firstRow = Import-Csv -LiteralPath $csvFullPath | Select-Object -First 1
if (-not $firstRow) { throw 'The CSV contains no data rows.' }
$headers = @($firstRow.PSObject.Properties.Name)
foreach ($required in @('File Name', 'Size', 'Allocated', 'Modified', 'Attributes', 'Files', 'Folders')) {
    if ($headers -notcontains $required) { throw "Required WizTree column is missing: $required" }
}

function Convert-WizTreeAllocated {
    param([string]$Text)
    $raw = if ($null -eq $Text) { '' } else { $Text.Trim() }
    $hardLink = $raw -match '^0[0-9]+$' -and $raw -notmatch '^0+$'
    [int64]$value = 0
    if (-not [int64]::TryParse($raw, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$value)) {
        throw "Invalid Allocated value '$Text'."
    }
    return [pscustomobject]@{
        raw       = $raw
        value     = $value
        effective = if ($hardLink) { [int64]0 } else { $value }
        hard_link = $hardLink
    }
}

function Add-TopRecord {
    param(
        [System.Collections.SortedList]$List,
        [object]$Record,
        [int]$Limit,
        [int64]$Sequence
    )
    $key = ('{0:D20}-{1:D16}' -f [int64]$Record.allocated_bytes, $Sequence)
    $List.Add($key, $Record)
    if ($List.Count -gt $Limit) { $List.RemoveAt(0) }
}

function Convert-SortedListDescending {
    param([System.Collections.SortedList]$List)
    $result = @()
    for ($index = $List.Count - 1; $index -ge 0; $index--) {
        $result += $List.GetByIndex($index)
    }
    return $result
}

function Escape-MarkdownCell {
    param([object]$Value)
    if ($null -eq $Value) { return '' }
    return ([string]$Value).Replace('|', '\|').Replace("`r", ' ').Replace("`n", ' ')
}

$topFileList = New-Object System.Collections.SortedList
$topFolderList = New-Object System.Collections.SortedList
$groups = @{}
[int64]$sequence = 0
[int64]$rowCount = 0
[int64]$fileRows = 0
[int64]$folderRows = 0
[int64]$hardLinkRows = 0
[int64]$effectiveAllocated = 0
[int64]$parseWarnings = 0

Write-Host "Analyzing $csvFullPath..."
Import-Csv -LiteralPath $csvFullPath | ForEach-Object {
    $rowCount++
    $sequence++
    $rawPath = [string]$_.'File Name'
    if ([string]::IsNullOrWhiteSpace($rawPath)) {
        $parseWarnings++
        return
    }

    try { $allocated = Convert-WizTreeAllocated ([string]$_.Allocated) }
    catch {
        $parseWarnings++
        return
    }

    $isFolder = $rawPath.EndsWith('\')
    $record = [pscustomobject][ordered]@{
        path            = $rawPath
        allocated_bytes = [int64]$allocated.effective
        reported_bytes  = [int64]$allocated.value
        modified        = [string]$_.Modified
        hard_link       = [bool]$allocated.hard_link
    }

    if ($isFolder) {
        $folderRows++
        Add-TopRecord -List $topFolderList -Record $record -Limit $TopFolders -Sequence $sequence
        return
    }

    $fileRows++
    if ($allocated.hard_link) { $hardLinkRows++ }
    $effectiveAllocated += [int64]$allocated.effective
    Add-TopRecord -List $topFileList -Record $record -Limit $TopFiles -Sequence $sequence

    $candidateHint = (
        $rawPath.IndexOf('\Temp\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\CrashDumps\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\Cache\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\cache2\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\GPUCache\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\CacheStorage\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\npm-cache\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\.nuget\packages\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\.gradle\caches\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\SoftwareDistribution\Download\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\DeliveryOptimization\Cache\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.IndexOf('\$Recycle.Bin\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or
        $rawPath.EndsWith('\MEMORY.DMP', [System.StringComparison]::OrdinalIgnoreCase) -or
        $rawPath.IndexOf('\Minidump\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0
    )
    if (-not $candidateHint) { return }

    try { $classification = Get-WizTreeCleanupClassification $rawPath }
    catch {
        $parseWarnings++
        return
    }
    if ($classification.tier -gt 2) { return }

    $groupKey = "$($classification.tier)|$($classification.id)|$($classification.root.ToLowerInvariant())"
    if (-not $groups.ContainsKey($groupKey)) {
        $groups[$groupKey] = [pscustomobject][ordered]@{
            tier                = [int]$classification.tier
            id                  = [string]$classification.id
            label               = [string]$classification.label
            root                = [string]$classification.root
            suggested_action    = [string]$classification.suggested_action
            raw_cleanup_allowed = [bool]$classification.raw_cleanup_allowed
            allocated_bytes     = [int64]0
            file_count          = [int64]0
            latest_modified     = ''
        }
    }
    $group = $groups[$groupKey]
    $group.allocated_bytes = [int64]$group.allocated_bytes + [int64]$allocated.effective
    $group.file_count = [int64]$group.file_count + 1
    $modified = [string]$_.Modified
    if ($modified -gt [string]$group.latest_modified) { $group.latest_modified = $modified }
}

$topFilesOutput = @(Convert-SortedListDescending $topFileList)
$topFoldersOutput = @(Convert-SortedListDescending $topFolderList)
$candidateGroups = @($groups.Values | Sort-Object tier, @{ Expression = 'allocated_bytes'; Descending = $true })

$tier3Evidence = @()
foreach ($entry in @($topFoldersOutput + $topFilesOutput)) {
    try { $classification = Get-WizTreeCleanupClassification ([string]$entry.path) }
    catch { continue }
    if ($classification.tier -eq 3 -and $tier3Evidence.Count -lt 20) {
        $tier3Evidence += [pscustomobject][ordered]@{
            path            = $entry.path
            allocated_bytes = [int64]$entry.allocated_bytes
            reason          = $classification.label
        }
    }
}

$analysis = [ordered]@{
    schema_version = 1
    generated_at_utc = [DateTime]::UtcNow.ToString('o')
    source_csv = $csvFullPath
    source_csv_last_write_utc = (Get-Item -LiteralPath $csvFullPath).LastWriteTimeUtc.ToString('o')
    headers = $headers
    stats = [ordered]@{
        rows = $rowCount
        file_rows = $fileRows
        folder_rows = $folderRows
        hard_link_rows_excluded = $hardLinkRows
        effective_allocated_bytes = $effectiveAllocated
        parse_warnings = $parseWarnings
    }
    top_files = $topFilesOutput
    top_folders = $topFoldersOutput
    candidate_groups = $candidateGroups
    tier3_evidence = $tier3Evidence
}

$analysisPath = Join-Path $outputFullPath 'wiztree-analysis.json'
$reportPath = Join-Path $outputFullPath 'wiztree-cleanup-report.md'
Write-Utf8File -Path $analysisPath -Content ($analysis | ConvertTo-Json -Depth 8)

$lines = New-Object System.Collections.Generic.List[string]
$lines.Add('# Windows disk cleanup report')
$lines.Add('')
$lines.Add('## Status')
$lines.Add('')
$lines.Add('- Phase: analysis; awaiting itemized Tier 1 approval')
$lines.Add("- Source CSV: $(Escape-MarkdownCell $csvFullPath)")
$lines.Add("- CSV timestamp (UTC): $($analysis.source_csv_last_write_utc)")
$lines.Add("- Report timestamp (UTC): $($analysis.generated_at_utc)")
$lines.Add('- Target machine verified: not yet; verify before cleanup')
$lines.Add('')
$lines.Add('## Scan summary')
$lines.Add('')
$lines.Add('| Metric | Value |')
$lines.Add('|---|---:|')
$lines.Add("| File rows | $fileRows |")
$lines.Add("| Folder rows | $folderRows |")
$lines.Add("| Effective allocated bytes from file rows | $(Format-ByteSize $effectiveAllocated) |")
$lines.Add("| Hard-link rows excluded | $hardLinkRows |")
$lines.Add("| Parse warnings | $parseWarnings |")
$lines.Add('')

foreach ($tier in @(1, 2)) {
    $title = if ($tier -eq 1) { '## Tier 1 - low-risk after confirmation' } else { '## Tier 2 - investigate and choose' }
    $lines.Add($title)
    $lines.Add('')
    $lines.Add('| Select | Exact root | Estimated reclaimable | Files | Latest modified | Suggested method | Raw cleanup allowed |')
    $lines.Add('|---|---|---:|---:|---|---|---|')
    $tierGroups = @($candidateGroups | Where-Object { $_.tier -eq $tier })
    if ($tierGroups.Count -eq 0) {
        $lines.Add('|  | No matching candidates detected | 0 B | 0 |  |  | no |')
    }
    else {
        foreach ($group in $tierGroups) {
            $lines.Add("| [ ] | $(Escape-MarkdownCell $group.root) | $(Format-ByteSize ([int64]$group.allocated_bytes)) | $($group.file_count) | $(Escape-MarkdownCell $group.latest_modified) | $(Escape-MarkdownCell $group.suggested_action) | $($group.raw_cleanup_allowed) |")
        }
    }
    $lines.Add('')
}

$lines.Add('## Tier 3 - report only')
$lines.Add('')
$lines.Add('| Path | Allocated | Why direct deletion is unsafe |')
$lines.Add('|---|---:|---|')
foreach ($entry in $tier3Evidence) {
    $lines.Add("| $(Escape-MarkdownCell $entry.path) | $(Format-ByteSize ([int64]$entry.allocated_bytes)) | $(Escape-MarkdownCell $entry.reason) |")
}
if ($tier3Evidence.Count -eq 0) { $lines.Add('|  | 0 B | No large Tier 3 evidence rows were generated. |') }
$lines.Add('')
$lines.Add('## Largest files')
$lines.Add('')
$lines.Add('| Path | Allocated | Modified | Hard-link row |')
$lines.Add('|---|---:|---|---|')
foreach ($entry in $topFilesOutput) {
    $lines.Add("| $(Escape-MarkdownCell $entry.path) | $(Format-ByteSize ([int64]$entry.allocated_bytes)) | $(Escape-MarkdownCell $entry.modified) | $($entry.hard_link) |")
}
$lines.Add('')
$lines.Add('## Largest folders')
$lines.Add('')
$lines.Add('Folder values are aggregate evidence. Do not sum this table.')
$lines.Add('')
$lines.Add('| Path | Allocated | Modified |')
$lines.Add('|---|---:|---|')
foreach ($entry in $topFoldersOutput) {
    $lines.Add("| $(Escape-MarkdownCell $entry.path) | $(Format-ByteSize ([int64]$entry.allocated_bytes)) | $(Escape-MarkdownCell $entry.modified) |")
}
$lines.Add('')
$lines.Add('## Approval history')
$lines.Add('')
$lines.Add('| Time | Tier | Plan ID | Approved paths | Result |')
$lines.Add('|---|---|---|---:|---|')
$lines.Add('')
$lines.Add('## Execution history')
$lines.Add('')
$lines.Add('| Time | Plan ID | Estimated bytes | Observed free-space change | Successes | Skips | Failures | Audit log |')
$lines.Add('|---|---|---:|---:|---:|---:|---:|---|')
$lines.Add('')
$lines.Add('## Next decision')
$lines.Add('')
$lines.Add('Review Tier 1 paths and side effects. No deletion has occurred. Create an approval manifest only for exact paths the user selects.')

Write-Utf8File -Path $reportPath -Content ($lines -join [Environment]::NewLine)

[pscustomobject]@{
    AnalysisJson = $analysisPath
    ReportMarkdown = $reportPath
    FileRows = $fileRows
    FolderRows = $folderRows
    EffectiveAllocatedBytes = $effectiveAllocated
    CandidateGroups = $candidateGroups.Count
    ParseWarnings = $parseWarnings
} | Format-List
