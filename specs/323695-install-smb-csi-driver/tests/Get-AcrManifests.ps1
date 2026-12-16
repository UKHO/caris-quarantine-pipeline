#Requires -Version 7.0
<#
.SYNOPSIS
    Read-only capture of the manifest of every tag in an ACR, for the detect-platform comparison.

.DESCRIPTION
    Lists every repository and tag, saves each tag's manifest from `az acr manifest show`, and for
    single-platform manifests also fetches the config blob's `os` over the registry REST API.
    Changes nothing in the registry. The registry token is held in memory only and never written or printed.

.OUTPUTS
    <OutDir>/captures.json: one record per tag (Repository, Tag, AzExit, ManifestJson, ConfigOs, Error).
#>
[CmdletBinding()]
param(
    [string] $Registry = 'ukhoacr',
    [string] $OutDir = (Join-Path $PSScriptRoot 'out'),
    [int] $ThrottleLimit = 8
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$registryHost = "$Registry.azurecr.io"

Write-Host "Listing repositories and tags in $Registry..."
$repos = az acr repository list -n $Registry --top 5000 -o json --only-show-errors | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or -not $repos) { throw "Could not list repositories in $Registry (check az login, subscription and AcrPull)." }
$tags = $repos | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
    $repo = $_
    $json = az acr repository show-tags -n $using:Registry --repository $repo --top 5000 -o json --only-show-errors
    if ($LASTEXITCODE -ne 0) { [pscustomobject]@{ Repository = $repo; Tag = $null; Failed = $true }; return }
    foreach ($x in ($json | ConvertFrom-Json)) { [pscustomobject]@{ Repository = $repo; Tag = $x; Failed = $false } }
}
# A repository whose tags cannot be listed would silently drop out of the comparison.
$failedRepos = @($tags | Where-Object Failed | ForEach-Object Repository)
if ($failedRepos) { throw "Could not list tags for $($failedRepos.Count) repositories: $($failedRepos -join ', ')" }
Write-Host "Found $(@($repos).Count) repositories and $(@($tags).Count) tags. Capturing manifests (several minutes)..."

$refresh = (az acr login --name $Registry --expose-token --only-show-errors -o json | ConvertFrom-Json).accessToken

$captures = $tags | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
    $repo = $_.Repository; $tag = $_.Tag; $reg = $using:Registry; $h = $using:registryHost
    $rec = [ordered]@{ Repository = $repo; Tag = $tag; AzExit = $null; ManifestJson = $null; ConfigOs = $null; Error = $null }
    try {
        $json = az acr manifest show --registry $reg --name "${repo}:${tag}" --only-show-errors 2>&1
        $rec.AzExit = $LASTEXITCODE
        $rec.ManifestJson = ($json | Out-String).Trim()
        if ($LASTEXITCODE -eq 0) {
            $m = $rec.ManifestJson | ConvertFrom-Json
            if (-not $m.manifests -and -not $m.subject -and $m.config.digest) {
                $body = @{ grant_type = 'refresh_token'; service = $h; scope = "repository:${repo}:pull"; refresh_token = $using:refresh }
                $token = (Invoke-RestMethod -Uri "https://$h/oauth2/token" -Method POST -Body $body).access_token
                $cfg = Invoke-RestMethod -Uri "https://$h/v2/$repo/blobs/$($m.config.digest)" -Headers @{ Authorization = "Bearer $token" }
                $rec.ConfigOs = if ($cfg -is [string]) { $null } else { $cfg.os }
            }
        }
    }
    catch { $rec.Error = $_.Exception.Message }
    [pscustomobject]$rec
}
$captures = @($captures | Sort-Object Repository, Tag)
$captures | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $OutDir 'captures.json')
Write-Host ("Captured {0} tags: az failures {1}, capture errors {2}, single-platform config OS read {3}." -f
    $captures.Count, @($captures | Where-Object AzExit -ne 0).Count, @($captures | Where-Object Error).Count, @($captures | Where-Object ConfigOs).Count)
