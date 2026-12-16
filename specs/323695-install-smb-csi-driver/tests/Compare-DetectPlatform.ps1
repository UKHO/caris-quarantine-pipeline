#Requires -Version 7.0
<#
.SYNOPSIS
    Offline replay of the detect-platform step from two git refs against captured manifests.

.DESCRIPTION
    Extracts the inline script of templates/steps/detect-platform.yml at OldRef and NewRef and runs each
    against every captured manifest. `az` and `Invoke-RestMethod` are stubbed to serve the captured data,
    so no network call is made and the whole step (fetch, fallbacks, outputs) is exercised.

    With -RestOnly the stubbed `az acr manifest show` fails, so every case goes through the REST fallback.

.OUTPUTS
    One row per case (also written to OutPath as CSV). Verdict is:
      same                       old and new produce the same os, skip and pass/fail
      expected (windows/ list)   they differ, for a manifest list under windows/, and the new outcome is what the
                                 windows/ rule requires (windows when a Windows entry exists, otherwise the
                                 missing-windows failure; referrer indexes must not change)
      UNEXPECTED                 they differ anywhere else
#>
[CmdletBinding()]
param(
    [string] $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path,
    # The base of PR #26. origin/main becomes the new code once the PR merges.
    [string] $OldRef = 'a4adf72fe0f4739c1159b17036aa78653225afeb',
    [string] $NewRef = 'HEAD',
    [string] $CapturePath = (Join-Path $PSScriptRoot 'out\captures.json'),
    [string] $OutPath = (Join-Path $PSScriptRoot 'out\results.csv'),
    [switch] $RestOnly
)
$ErrorActionPreference = 'Stop'
$captures = Get-Content $CapturePath -Raw | ConvertFrom-Json
# A capture that failed to read would replay as missing data (for example os=null, then linux) and hide a difference.
$failed = @($captures | Where-Object Error)
if ($failed) {
    throw "$($failed.Count) captures have errors; recapture before comparing: " +
        (($failed | ForEach-Object { "$($_.Repository):$($_.Tag) ($($_.Error))" }) -join '; ')
}

function Get-Inline([string] $Ref) {
    $text = (git -C $RepoRoot show "${Ref}:templates/steps/detect-platform.yml") -join "`n"
    if ($LASTEXITCODE -ne 0) { throw "Cannot read detect-platform.yml at $Ref (git fetch?)." }
    $m = [regex]::Match($text, '(?s)inlineScript: \|\n(.*)$')
    if (-not $m.Success) { throw "No inlineScript in detect-platform.yml at $Ref" }
    $m.Groups[1].Value
}

# Each ref runs against its own copy of the scripts it references under $(Build.SourcesDirectory).
function New-RefTree([string] $Ref) {
    $tree = Join-Path ([IO.Path]::GetTempPath()) "detect-platform-$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Force (Join-Path $tree 'scripts/container') | Out-Null
    $selector = git -C $RepoRoot show "${Ref}:scripts/container/Select-ImagePlatform.ps1" 2>$null
    if ($LASTEXITCODE -eq 0) { $selector | Set-Content (Join-Path $tree 'scripts/container/Select-ImagePlatform.ps1') }
    $tree
}

$sides = @{
    Old = @{ Script = Get-Inline $OldRef; Tree = New-RefTree $OldRef }
    New = @{ Script = Get-Inline $NewRef; Tree = New-RefTree $NewRef }
}

function Invoke-Replay($Side, $Capture) {
    $s = $Side.Script.Replace('${{ parameters.sourceHost }}', 'ukhoacr.azurecr.io').
        Replace('${{ parameters.sourceRepository }}', $Capture.Repository).
        Replace('${{ parameters.sourceTag }}', $Capture.Tag).
        Replace('$(Build.SourcesDirectory)', $Side.Tree)
    $path = Join-Path ([IO.Path]::GetTempPath()) "detect-platform-replay-$([guid]::NewGuid().ToString('N')).ps1"
    # AzureCLI@2 runs pscore scripts with powerShellErrorActionPreference 'stop' by default.
    Set-Content $path ("`$ErrorActionPreference = 'Stop'`n" + $s)
    $global:ReplayCapture = $Capture
    $global:ReplayRestOnly = [bool]$RestOnly
    function global:az {
        $c = $global:ReplayCapture
        if ($args -contains 'login') { $global:LASTEXITCODE = 0; return '{"accessToken":"stub"}' }
        if ($args -contains 'manifest') {
            if ($global:ReplayRestOnly) { $global:LASTEXITCODE = 1; return 'stubbed az failure' }
            $global:LASTEXITCODE = $c.AzExit; return $c.ManifestJson
        }
        throw "unexpected az call: $args"
    }
    function global:Invoke-RestMethod {
        param($Uri, $Method, $Body, $Headers)
        $c = $global:ReplayCapture
        if ($Uri -like '*/oauth2/token') { return [pscustomobject]@{ access_token = 'stub' } }
        if ($Uri -like '*/blobs/*') { return [pscustomobject]@{ os = $c.ConfigOs } }
        if ($Uri -like '*/manifests/*') {
            if ($c.AzExit -ne 0) { throw 'stubbed: manifest not available' }
            return ($c.ManifestJson | ConvertFrom-Json)
        }
        throw "unexpected REST call: $Uri"
    }
    $r = [ordered]@{ Os = $null; Skip = $null; Error = $null }
    try {
        $out = (& $path 6>&1 | Out-String)
        $r.Os = [regex]::Match($out, 'variable=os;isOutput=true\](\S*)').Groups[1].Value
        $r.Skip = [regex]::Match($out, 'variable=skip;isOutput=true\](\S+)').Groups[1].Value
    }
    catch { $r.Error = $_.Exception.Message }
    finally {
        Remove-Item function:\az, function:\Invoke-RestMethod -ErrorAction SilentlyContinue
        Remove-Item $path -ErrorAction SilentlyContinue
    }
    [pscustomobject]$r
}

# A changed outcome for a windows/ manifest list is only expected if it is what the new rule should give,
# worked out from the manifest independently of the code under test.
function Test-WindowsListOutcome($Manifest, $New) {
    $runnable = @($Manifest.manifests | Where-Object { $_.platform.os -and $_.platform.os -ne 'unknown' })
    if ($runnable.Count -eq 0) { return $false }   # referrer index: the rule must not change it
    if ($runnable | Where-Object { $_.platform.os -eq 'windows' }) {
        return (-not $New.Error -and $New.Os -eq 'windows' -and $New.Skip -eq 'false')
    }
    [bool]($New.Error -match 'under windows/ but has no runnable windows entry')
}

try {
    $results = foreach ($c in $captures) {
        $o = Invoke-Replay $sides.Old $c
        $n = Invoke-Replay $sides.New $c
        $manifest = if ($c.AzExit -eq 0) { $c.ManifestJson | ConvertFrom-Json }
        $kind = if (-not $manifest) { 'unreadable' } elseif ($manifest.manifests) { 'list' } elseif ($manifest.subject) { 'referrer' } else { 'single' }
        $platforms = if ($kind -eq 'list') {
            ($manifest.manifests | ForEach-Object { if ($_.platform) { "$($_.platform.os)/$($_.platform.architecture)" } else { $_.artifactType } }) -join ' '
        }
        $same = ($o.Os -eq $n.Os) -and ($o.Skip -eq $n.Skip) -and ([bool]$o.Error -eq [bool]$n.Error)
        $verdict = if ($same) { 'same' }
            elseif ($c.Repository -like 'windows/*' -and $kind -eq 'list' -and (Test-WindowsListOutcome $manifest $n)) { 'expected (windows/ list)' }
            else { 'UNEXPECTED' }
        [pscustomobject]@{
            Repository = $c.Repository; Tag = $c.Tag; Kind = $kind; Platforms = $platforms; ConfigOs = $c.ConfigOs
            Expect = $c.Expect
            OldOs = $o.Os; OldSkip = $o.Skip; OldError = $o.Error
            NewOs = $n.Os; NewSkip = $n.Skip; NewError = $n.Error; Verdict = $verdict
        }
    }
}
finally {
    $sides.Values | ForEach-Object { Remove-Item $_.Tree -Recurse -Force -ErrorAction SilentlyContinue }
}
New-Item -ItemType Directory -Force (Split-Path $OutPath) | Out-Null
$results | Export-Csv $OutPath -NoTypeInformation
$results
