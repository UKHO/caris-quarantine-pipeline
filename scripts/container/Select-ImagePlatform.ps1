#Requires -Version 7.0
<#
.SYNOPSIS
    Chooses the platform OS that the quarantine pipeline scans and promotes an image as.

.DESCRIPTION
    Pure selection rule used by templates/steps/detect-platform.yml. It makes no network calls:
    the caller fetches the manifest (and, for a single-platform manifest, the config blob OS).

    - A manifest list under windows/ with a runnable windows entry returns windows; with runnable
      entries but none for windows it throws, so nothing is promoted as the wrong platform.
    - Any other manifest list returns its first runnable entry (os set and not 'unknown').
    - A list with no runnable entries, or a manifest with a subject, is a referrer and is skipped.
    - A single-platform manifest uses the config blob OS.
    - With no OS, a referrer (or sha256-<digest> fallback tag) is skipped; anything else is linux.

.OUTPUTS
    [pscustomobject] with Os (string, '' when skipped) and Skip (bool).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $Repository,

    [Parameter(Mandatory)]
    [string] $Tag,

    [object] $Manifest,

    [string] $ConfigOs
)

$os = $null
$isReferrer = $false

# OCI referrers (e.g. notation signatures) use a fallback tag of the form sha256-<64 hex>.
$looksLikeReferrerTag = $Tag -match '^sha256-[0-9a-f]{64}$'

if ($Manifest -and $Manifest.manifests) {
    $runnable = @($Manifest.manifests | Where-Object { $_.platform.os -and $_.platform.os -ne 'unknown' })
    if ($runnable.Count -eq 0) {
        $isReferrer = $true
    }
    elseif ($Repository -match '^windows/') {
        $windowsEntry = $runnable | Where-Object { $_.platform.os -eq 'windows' } | Select-Object -First 1
        if (-not $windowsEntry) {
            $found = ($runnable | ForEach-Object { "$($_.platform.os)/$($_.platform.architecture)" }) -join ', '
            throw "Manifest list ${Repository}:${Tag} is under windows/ but has no runnable windows entry (found: $found)."
        }
        $os = 'windows'
    }
    else {
        $os = $runnable[0].platform.os
    }
}
elseif ($Manifest -and $Manifest.subject) {
    $isReferrer = $true
}
elseif ($ConfigOs) {
    $os = $ConfigOs
}

if (-not $os -and ($isReferrer -or $looksLikeReferrerTag)) {
    return [pscustomobject]@{ Os = ''; Skip = $true }
}

if (-not $os) {
    $os = 'linux'
}

[pscustomobject]@{ Os = $os; Skip = $false }
