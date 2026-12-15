#Requires -Version 7.0
<#
.SYNOPSIS
    Runs the whole detect-platform comparison for PR #26 and prints a pass/fail summary.

.DESCRIPTION
    1. Captures every tag's manifest from the registry (read-only; skip with -SkipCapture to reuse out/).
    2. Builds the upstream csi-node-driver-registrar positive controls.
    3. Replays detect-platform.yml from OldRef and NewRef against the captures, on the az path and the
       REST-fallback path, plus a control run of OldRef against itself.
    4. Checks the outcomes and exits 1 if any check fails.

    Results are written to out/ (gitignored). See README.md.
#>
[CmdletBinding()]
param(
    [string] $Registry = 'ukhoacr',
    [string] $OldRef = 'a4adf72fe0f4739c1159b17036aa78653225afeb',
    [string] $NewRef = 'HEAD',
    [string] $OutDir = (Join-Path $PSScriptRoot 'out'),
    [switch] $SkipCapture
)
$ErrorActionPreference = 'Stop'
$compare = Join-Path $PSScriptRoot 'Compare-DetectPlatform.ps1'
$captures = Join-Path $OutDir 'captures.json'
$positive = Join-Path $OutDir 'captures-positive.json'

if (-not $SkipCapture -or -not (Test-Path $captures)) {
    & (Join-Path $PSScriptRoot 'Get-AcrManifests.ps1') -Registry $Registry -OutDir $OutDir
}
if (-not $SkipCapture -or -not (Test-Path $positive)) {
    & (Join-Path $PSScriptRoot 'New-PositiveControls.ps1') -OutDir $OutDir
}

$newSha = git -C (Join-Path $PSScriptRoot '..\..\..') rev-parse --short $NewRef
Write-Host "Replaying detect-platform.yml: old $OldRef, new $NewRef ($newSha)..."
$runs = [ordered]@{
    'control (old vs old), az path' = & $compare -OldRef $OldRef -NewRef $OldRef -CapturePath $captures -OutPath (Join-Path $OutDir 'control.csv')
    'all tags, az path'             = & $compare -OldRef $OldRef -NewRef $NewRef -CapturePath $captures -OutPath (Join-Path $OutDir 'results-az.csv')
    'all tags, REST fallback path'  = & $compare -OldRef $OldRef -NewRef $NewRef -CapturePath $captures -OutPath (Join-Path $OutDir 'results-rest.csv') -RestOnly
    'positive controls, az path'    = & $compare -OldRef $OldRef -NewRef $NewRef -CapturePath $positive -OutPath (Join-Path $OutDir 'results-positive-az.csv')
    'positive controls, REST path'  = & $compare -OldRef $OldRef -NewRef $NewRef -CapturePath $positive -OutPath (Join-Path $OutDir 'results-positive-rest.csv') -RestOnly
}

function Test-Positive($Row) {
    switch ($Row.Expect) {
        'windows' { -not $Row.NewError -and $Row.NewOs -eq 'windows' -and $Row.NewSkip -eq 'false' }
        'linux'   { -not $Row.NewError -and $Row.NewOs -eq 'linux' -and $Row.NewSkip -eq 'false' }
        'fail'    { [bool]$Row.NewError }
        default   { $false }
    }
}

$failed = $false
$summary = foreach ($name in $runs.Keys) {
    $rows = @($runs[$name])
    $isPositive = $name -like 'positive*'
    $bad = if ($isPositive) { @($rows | Where-Object { -not (Test-Positive $_) }) }
        elseif ($name -like 'control*') { @($rows | Where-Object Verdict -ne 'same') }
        else { @($rows | Where-Object Verdict -eq 'UNEXPECTED') }
    if ($bad.Count -gt 0 -or $rows.Count -eq 0) { $failed = $true }
    [pscustomobject]@{
        Run      = $name
        Cases    = $rows.Count
        Same     = @($rows | Where-Object Verdict -eq 'same').Count
        Expected = @($rows | Where-Object Verdict -like 'expected*').Count
        Unexpected = @($rows | Where-Object Verdict -eq 'UNEXPECTED').Count
        NewErrors  = @($rows | Where-Object NewError).Count
        Result   = if ($bad.Count -eq 0 -and $rows.Count -gt 0) { 'PASS' } else { "FAIL ($($bad.Count))" }
    }
}
$summary | Format-Table -AutoSize | Out-String -Width 200 | Write-Host

$all = @($runs['all tags, az path'])
Write-Host ("Tags: {0} in {1} repositories; manifest lists {2}, single-platform {3}; new outputs: {4}." -f
    $all.Count, @($all.Repository | Sort-Object -Unique).Count, @($all | Where-Object Kind -eq 'list').Count,
    @($all | Where-Object Kind -eq 'single').Count,
    (($all | Group-Object { if ($_.NewSkip -eq 'true') { 'skip' } else { $_.NewOs } } | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '))
$runs['positive controls, az path'] | Format-Table Repository, Expect, OldOs, NewOs, @{ n = 'NewFails'; e = { [bool]$_.NewError } } -AutoSize | Out-String -Width 200 | Write-Host

if ($failed) { Write-Host 'RESULT: FAIL' -ForegroundColor Red; exit 1 }
Write-Host 'RESULT: PASS' -ForegroundColor Green
