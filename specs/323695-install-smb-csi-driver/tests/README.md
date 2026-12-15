# Detect-platform comparison: PR #26 against every image in `ukhoacr`

PR #26 changes how `templates/steps/detect-platform.yml` chooses the platform that quarantine scans and promotes an image as (master spec decision 0011). These scripts check that the change affects **only** manifest lists under `windows/`, and does not break any other image the pipeline has already handled.

They are a one-off, repeatable check, not a CI regression test.

## How it works

1. **Capture (read-only).** `Get-AcrManifests.ps1` lists every repository and tag in `ukhoacr` and saves each tag's manifest (`az acr manifest show`). For single-platform manifests it also saves the config blob's `os`, read over the registry REST API. Nothing in the registry changes. The registry token stays in memory and is never written or printed. The capture stops if any repository's tags cannot be listed, and `Compare-DetectPlatform.ps1` refuses captures with a recorded error, so an incomplete or failed capture cannot report PASS.
2. **Positive controls.** `ukhoacr` has no `windows/` manifest list whose first entry is Linux, so the real tags never reach the changed rule. `New-PositiveControls.ps1` fetches the real upstream `registry.k8s.io/sig-storage/csi-node-driver-registrar:v2.17.0` list (anonymous, read-only) and builds three cases from it:

   | Case | Manifest | Expected with the PR |
   |---|---|---|
   | `windows/k8s/sig-storage/csi-node-driver-registrar` | the real list (Linux first) | `windows` |
   | `k8s/sig-storage/csi-node-driver-registrar` | the same list, not under `windows/` | `linux` (unchanged) |
   | `windows/test/linux-only-list` | the list without its Windows entries | Detect fails |

3. **Replay (offline).** `Compare-DetectPlatform.ps1` extracts the **actual inline script** of `detect-platform.yml` at two git refs:
   - **old:** the PR's base `a4adf72`. Once the PR merges, `origin/main` *is* the new code.
   - **new:** `HEAD`.

   It runs both scripts against every captured manifest, with `az` and `Invoke-RestMethod` stubbed to serve the captured data. Each script runs with `$ErrorActionPreference = 'Stop'`, as `AzureCLI@2` does. This exercises the whole step (fetch, fallbacks, referrer handling, `os` and `skip` outputs), not only `Select-ImagePlatform.ps1`. With `-RestOnly`, the stubbed `az acr manifest show` fails, so every case goes through the REST fallback path instead.
4. **Check.** `Invoke-PlatformComparison.ps1` runs all of the above and exits 1 if any check fails:
   - a **control** run (old against old) must match on every tag, which proves the harness itself is deterministic;
   - on all tags, on the `az` and REST paths, no difference may occur outside a `windows/` manifest list, and a difference for a `windows/` list must be what the new rule requires, worked out from the manifest: `windows` (not skipped) when the list has a Windows entry, otherwise the missing-windows failure; a referrer index must not change. Anything else is `UNEXPECTED`;
   - the positive controls must give the expected result on both paths.

## How to run it

Prerequisites:
- PowerShell 7 and git.
- Azure CLI signed in (`az login`) to a subscription that can see `ukhoacr` (Caris Cloud Pre - P501), with at least `AcrPull` on it.
- Outbound HTTPS to `ukhoacr.azurecr.io` and `registry.k8s.io`.
- This branch checked out, with `a4adf72` available locally (`git fetch origin`).

```powershell
cd specs/323695-install-smb-csi-driver/tests
pwsh -NoProfile -File .\Invoke-PlatformComparison.ps1                # capture (~10 min) and compare
pwsh -NoProfile -File .\Invoke-PlatformComparison.ps1 -SkipCapture   # re-compare using out/ only (offline, ~2-3 min)
```

Optional parameters:
- `-Registry`: another ACR.
- `-OldRef` / `-NewRef`: other git refs, for example a later change to `detect-platform.yml`.
- `-OutDir`: another output folder.

Outputs go to `out/`, which is gitignored: `captures.json`, `captures-positive.json` and one CSV per run. Each CSV row records the repository, tag, manifest kind, platforms, the old and new `os`/`skip`/error, and a verdict (`same`, `expected (windows/ list)` or `UNEXPECTED`).

## Results, 2026-12-15

Run by the factory for PBI 323695: old `a4adf72` (PR base), new `3f08d8e` (PR head). The result CSVs and raw captures are not committed; rerun the comparison to regenerate them in `out/`.

| Run | Cases | Same | Expected change | Unexpected | Detect fails (new) | Result |
|---|---|---|---|---|---|---|
| Control (old against old), `az` path | 257 | 257 | 0 | 0 | 0 | PASS |
| All tags, `az` path | 257 | 257 | 0 | 0 | 0 | PASS |
| All tags, REST fallback path | 257 | 257 | 0 | 0 | 0 | PASS |
| Positive controls, `az` path | 3 | 1 | 2 | 0 | 1 (by design) | PASS |
| Positive controls, REST path | 3 | 1 | 2 | 0 | 1 (by design) | PASS |

**The PR changes nothing for any image in `ukhoacr` today.** All 257 tags in 81 repositories produce identical outputs before and after, on both manifest paths, with no new failures.

What the 257 tags cover:
- **222 manifest lists and 35 single-platform manifests.**
- **226 promoted as `linux`.** This includes 10 Helm chart tags (`caris/charts/*`) whose config has no `os`, which fall back to `linux` as before.
- **11 promoted as `windows`:**
  - `windows/ghcr/windows-exporter` (6 lists) and `windows/k8s/sig-storage/smbplugin` (1 list). All seven `windows/` lists hold Windows entries only, sometimes with `unknown/unknown` attestations, so the old first-entry rule already chose Windows.
  - `prometheus-community/windows-exporter` (1 list) and `caris/process-runner` (3 single-platform images).
- **20 skipped.** These are notation signature indexes with `sha256-<digest>` tags, skipped as before.
- **3 multi-OS lists outside `windows/`** (`k8s/sig-storage/csi-node-driver-registrar:v2.17.0`, `k8s/sig-storage/livenessprobe:v2.19.0`, `k8s/sig-storage/smbplugin:v1.20.4`) keep their first entry, `linux`. This is unchanged and intended.

Positive controls (same on both paths):
- the upstream registrar list under `windows/` changes from `linux` to `windows`, which is the fix;
- the same list outside `windows/` stays `linux`;
- a `windows/` list with no Windows entry now fails Detect instead of being promoted as Linux.

Limits:
- It replays the Detect step only, which is the only pipeline file the PR changes. The scan, push and alert stages are untouched.
- It does not check that the YAML templates expand; the PR's `assertions/Select-ImagePlatform.Tests.ps1` parses the YAML and the inline script.
- It covers the tags in `ukhoacr` on the day of the capture. Tags deleted earlier, or images not yet imported, are not covered except through the positive controls.
