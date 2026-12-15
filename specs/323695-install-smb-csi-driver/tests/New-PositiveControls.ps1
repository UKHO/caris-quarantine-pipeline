#Requires -Version 7.0
<#
.SYNOPSIS
    Builds positive-control cases from the real upstream csi-node-driver-registrar manifest list.

.DESCRIPTION
    ukhoacr holds no windows/ manifest list whose first entry is Linux, so the captured tags never reach
    the changed rule. This fetches registry.k8s.io/sig-storage/csi-node-driver-registrar:v2.17.0
    anonymously (read-only) and writes three cases that do:

      1. windows/k8s/sig-storage/csi-node-driver-registrar  the real list (Linux first)          -> expect windows
      2. k8s/sig-storage/csi-node-driver-registrar          the same list, not under windows/    -> expect linux
      3. windows/test/linux-only-list                       the list without its Windows entries -> expect Detect to fail

.OUTPUTS
    <OutDir>/captures-positive.json in the same shape as captures.json, with an Expect field.
#>
[CmdletBinding()]
param(
    [string] $OutDir = (Join-Path $PSScriptRoot 'out'),
    [string] $Source = 'https://registry.k8s.io/v2/sig-storage/csi-node-driver-registrar/manifests/v2.17.0'
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutDir | Out-Null

$accept = 'application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json'
$raw = (Invoke-WebRequest -Uri $Source -Headers @{ Accept = $accept }).Content
if ($raw -is [byte[]]) { $raw = [Text.Encoding]::UTF8.GetString($raw) }
$list = $raw | ConvertFrom-Json
if (-not $list.manifests) { throw "$Source did not return a manifest list." }
Write-Host ("Upstream entries: " + (($list.manifests | ForEach-Object { "$($_.platform.os)/$($_.platform.architecture)" }) -join ' '))

$linuxOnly = $raw | ConvertFrom-Json
$linuxOnly.manifests = @($linuxOnly.manifests | Where-Object { $_.platform.os -eq 'linux' })

function New-Case([string] $Repository, [string] $Json, [string] $Expect) {
    [pscustomobject]@{ Repository = $Repository; Tag = 'v2.17.0'; AzExit = 0; ManifestJson = $Json; ConfigOs = $null; Error = $null; Expect = $Expect }
}
@(
    (New-Case 'windows/k8s/sig-storage/csi-node-driver-registrar' $raw 'windows')
    (New-Case 'k8s/sig-storage/csi-node-driver-registrar' $raw 'linux')
    (New-Case 'windows/test/linux-only-list' ($linuxOnly | ConvertTo-Json -Depth 10 -Compress) 'fail')
) | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $OutDir 'captures-positive.json')
Write-Host "Wrote 3 positive-control cases."
