Set-StrictMode -Version Latest

function Get-CanonicalPath {
    param([Parameter(Mandatory = $true)][string]$Path)

    if ($Path.IndexOfAny([char[]]'*?[]') -ge 0) {
        throw "Wildcards are not allowed in cleanup paths: $Path"
    }

    $expanded = [Environment]::ExpandEnvironmentVariables($Path)
    if (-not [System.IO.Path]::IsPathRooted($expanded)) {
        throw "Path must be absolute: $Path"
    }

    $full = [System.IO.Path]::GetFullPath($expanded)
    $root = [System.IO.Path]::GetPathRoot($full)
    if ([string]::Equals($full, $root, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $root
    }
    return $full.TrimEnd('\')
}

function Test-PathInsideRoot {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Root
    )

    $canonicalPath = Get-CanonicalPath $Path
    $canonicalRoot = Get-CanonicalPath $Root
    if ([string]::Equals($canonicalPath, $canonicalRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $false
    }
    $prefix = $canonicalRoot.TrimEnd('\') + '\'
    return $canonicalPath.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)
}

function New-Classification {
    param(
        [string]$Id,
        [int]$Tier,
        [string]$Label,
        [string]$Root,
        [string]$SuggestedAction,
        [bool]$RawCleanupAllowed
    )
    return [pscustomobject]@{
        id                  = $Id
        tier                = $Tier
        label               = $Label
        root                = $Root
        suggested_action    = $SuggestedAction
        raw_cleanup_allowed = $RawCleanupAllowed
    }
}

function Get-WizTreeCleanupClassification {
    param([Parameter(Mandatory = $true)][string]$Path)

    $canonical = Get-CanonicalPath $Path
    $patterns = @(
        @{ Pattern = '^([A-Za-z]:\\Users\\[^\\]+\\AppData\\Local\\Temp)(?:\\|$)'; Id = 'user-temp'; Tier = 1; Label = 'Per-user temporary files'; Action = 'clear_directory_contents'; Allow = $true },
        @{ Pattern = '^([A-Za-z]:\\Windows\\Temp)(?:\\|$)'; Id = 'windows-temp'; Tier = 1; Label = 'Windows temporary files'; Action = 'clear_directory_contents'; Allow = $true },
        @{ Pattern = '^([A-Za-z]:\\Users\\[^\\]+\\AppData\\Local\\CrashDumps)(?:\\|$)'; Id = 'user-crashdumps'; Tier = 1; Label = 'Per-user crash dumps'; Action = 'clear_directory_contents'; Allow = $true },
        @{ Pattern = '^([A-Za-z]:\\Users\\[^\\]+\\AppData\\Local\\(?:Google\\Chrome|Microsoft\\Edge|BraveSoftware\\Brave-Browser)\\User Data\\[^\\]+\\(?:Cache|Code Cache|GPUCache|Service Worker\\CacheStorage))(?:\\|$)'; Id = 'browser-cache'; Tier = 2; Label = 'Browser cache'; Action = 'clear_directory_contents'; Allow = $true },
        @{ Pattern = '^([A-Za-z]:\\Users\\[^\\]+\\AppData\\Local\\Mozilla\\Firefox\\Profiles\\[^\\]+\\cache2)(?:\\|$)'; Id = 'browser-cache'; Tier = 2; Label = 'Browser cache'; Action = 'clear_directory_contents'; Allow = $true },
        @{ Pattern = '^([A-Za-z]:\\Users\\[^\\]+\\(?:AppData\\Local\\pip\\Cache|AppData\\Local\\npm-cache|\.nuget\\packages|\.gradle\\caches|AppData\\Local\\Yarn\\Cache|AppData\\Local\\pnpm\\store))(?:\\|$)'; Id = 'developer-cache'; Tier = 2; Label = 'Developer package cache'; Action = 'clear_directory_contents'; Allow = $true },
        @{ Pattern = '^([A-Za-z]:\\Windows\\SoftwareDistribution\\Download)(?:\\|$)'; Id = 'windows-update-cache'; Tier = 2; Label = 'Windows Update download cache'; Action = 'use_windows_cleanup'; Allow = $false },
        @{ Pattern = '^([A-Za-z]:\\ProgramData\\Microsoft\\Windows\\DeliveryOptimization\\Cache)(?:\\|$)'; Id = 'delivery-optimization-cache'; Tier = 2; Label = 'Delivery Optimization cache'; Action = 'use_windows_cleanup'; Allow = $false },
        @{ Pattern = '^([A-Za-z]:\\\$Recycle\.Bin)(?:\\|$)'; Id = 'recycle-bin'; Tier = 2; Label = 'Recycle Bin'; Action = 'use_empty_recycle_bin'; Allow = $false },
        @{ Pattern = '^([A-Za-z]:\\Windows\\(?:Minidump|MEMORY\.DMP))(?:\\|$)'; Id = 'windows-dumps'; Tier = 2; Label = 'Windows diagnostic dump'; Action = 'investigate_then_delete'; Allow = $false }
    )

    foreach ($rule in $patterns) {
        $match = [regex]::Match($canonical, $rule.Pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if ($match.Success) {
            return New-Classification -Id $rule.Id -Tier $rule.Tier -Label $rule.Label -Root $match.Groups[1].Value -SuggestedAction $rule.Action -RawCleanupAllowed $rule.Allow
        }
    }

    $protectedPatterns = @(
        @{ Pattern = '^([A-Za-z]:\\Windows)(?:\\|$)'; Label = 'Windows system content' },
        @{ Pattern = '^([A-Za-z]:\\Program Files(?: \(x86\))?)(?:\\|$)'; Label = 'Installed program content' },
        @{ Pattern = '^([A-Za-z]:\\ProgramData)(?:\\|$)'; Label = 'Shared application data' },
        @{ Pattern = '^([A-Za-z]:\\System Volume Information)(?:\\|$)'; Label = 'System protection data' },
        @{ Pattern = '^([A-Za-z]:\\Users\\[^\\]+\\(?:Desktop|Documents|Downloads|Pictures|Music|Videos|Saved Games|OneDrive[^\\]*))(?:\\|$)'; Label = 'User-created or synchronized content' },
        @{ Pattern = '^([A-Za-z]:\\Users\\[^\\]+)(?:\\|$)'; Label = 'User profile content' }
    )
    foreach ($rule in $protectedPatterns) {
        $match = [regex]::Match($canonical, $rule.Pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if ($match.Success) {
            return New-Classification -Id 'protected-or-unknown' -Tier 3 -Label $rule.Label -Root $match.Groups[1].Value -SuggestedAction 'report_only' -RawCleanupAllowed $false
        }
    }

    $driveRoot = [System.IO.Path]::GetPathRoot($canonical)
    $relative = $canonical.Substring($driveRoot.Length).TrimStart('\')
    $firstPart = ($relative -split '\\')[0]
    $groupRoot = if ([string]::IsNullOrWhiteSpace($firstPart)) { $driveRoot } else { Join-Path $driveRoot $firstPart }
    return New-Classification -Id 'protected-or-unknown' -Tier 3 -Label 'Unknown disk content' -Root $groupRoot -SuggestedAction 'report_only' -RawCleanupAllowed $false
}

function Test-CleanupTarget {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][ValidateSet('clear_directory_contents', 'delete_file')][string]$Action,
        [Parameter(Mandatory = $true)][ValidateSet(1, 2)][int]$Tier,
        [Parameter(Mandatory = $true)][string]$AllowedRoot
    )

    try {
        $canonical = Get-CanonicalPath $Path
        $root = Get-CanonicalPath $AllowedRoot
        if (-not (Test-PathInsideRoot -Path $canonical -Root $root)) {
            throw "Target is not strictly below allowed root '$root'."
        }
        if (-not (Test-Path -LiteralPath $canonical)) {
            throw 'Target does not exist.'
        }

        $item = Get-Item -Force -LiteralPath $canonical -ErrorAction Stop
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'Cleanup roots cannot be reparse points, junctions, or symbolic links.'
        }

        $classification = Get-WizTreeCleanupClassification $canonical
        if ($classification.tier -ne $Tier) {
            throw "Manifest tier $Tier does not match validated tier $($classification.tier)."
        }
        if (-not $classification.raw_cleanup_allowed) {
            throw "This category requires a supported cleanup method: $($classification.suggested_action)."
        }

        if ($Action -eq 'clear_directory_contents' -and -not $item.PSIsContainer) {
            throw 'clear_directory_contents requires a directory.'
        }
        if ($Action -eq 'delete_file' -and $item.PSIsContainer) {
            throw 'delete_file requires one leaf file.'
        }

        return [pscustomobject]@{
            valid          = $true
            canonical_path = $canonical
            classification = $classification
            message        = 'Validated'
        }
    }
    catch {
        return [pscustomobject]@{
            valid          = $false
            canonical_path = $Path
            classification = $null
            message        = $_.Exception.Message
        }
    }
}

function Get-SafePathBytes {
    param([Parameter(Mandatory = $true)][string]$Path)

    $item = Get-Item -Force -LiteralPath $Path -ErrorAction Stop
    if (-not $item.PSIsContainer) {
        return [int64]$item.Length
    }

    [int64]$total = 0
    $stack = New-Object 'System.Collections.Generic.Stack[System.IO.DirectoryInfo]'
    $stack.Push([System.IO.DirectoryInfo]$item)
    while ($stack.Count -gt 0) {
        $directory = $stack.Pop()
        foreach ($child in $directory.EnumerateFileSystemInfos()) {
            if (($child.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                continue
            }
            if (($child.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0) {
                $stack.Push([System.IO.DirectoryInfo]$child)
            }
            else {
                $total += [int64]([System.IO.FileInfo]$child).Length
            }
        }
    }
    return $total
}

function Get-CleanupPlanId {
    param(
        [Parameter(Mandatory = $true)][string]$AllowedRoot,
        [Parameter(Mandatory = $true)][object[]]$Items
    )

    $normalized = @($Items | Sort-Object canonical_path, action, tier | ForEach-Object {
        [ordered]@{
            path   = $_.canonical_path
            action = $_.action
            tier   = [int]$_.tier
        }
    })
    $payload = [ordered]@{
        allowed_root = Get-CanonicalPath $AllowedRoot
        items        = $normalized
    } | ConvertTo-Json -Depth 6 -Compress

    $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = $sha.ComputeHash($bytes)
    }
    finally {
        $sha.Dispose()
    }
    return ([System.BitConverter]::ToString($hash)).Replace('-', '').ToLowerInvariant()
}

function Write-Utf8File {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $parent = Split-Path -Parent ([System.IO.Path]::GetFullPath($Path))
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText([System.IO.Path]::GetFullPath($Path), $Content, $encoding)
}

function Format-ByteSize {
    param([int64]$Bytes)
    if ($Bytes -ge 1TB) { return ('{0:N2} TB' -f ($Bytes / 1TB)) }
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N2} KB' -f ($Bytes / 1KB)) }
    return "$Bytes B"
}
