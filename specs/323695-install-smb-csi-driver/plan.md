# Implementation Plan: Promote the Windows variant of multi-arch images under `windows/`

**Branch**: `323695-install-smb-csi-driver` | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

**Source PBI**: Azure DevOps #323695 | **Master plan**: `platform-operations/specs/323695-install-smb-csi-driver/plans/master-plan.md`

## Summary

Move the platform choice out of the inline script in `templates/steps/detect-platform.yml` into a unit-tested PowerShell script. Add one rule: a manifest list under `windows/` selects `windows`, and fails if it has no Windows entry. Everything else is unchanged (master decision 0011).

## Technical Context

- **Trigger:** `quarantine-docker-manifest-list.yml` and `quarantine-oci-image-index.yml` fire on manifest-list pushes to `ukhoacr` and use `templates/container-scan-template.yml`.
- **Routing:** the `Detect` job (pool `Tiberius`) runs `steps/detect-platform.yml` (`AzureCLI@2`, `pscore`) and sets `platform.os` and `platform.skip`. `ContainerScanWindows` and `PushWindows` (`NautilusRelease`, `ltsc2022`) run when `os` is `windows`; otherwise `ContainerScanLinux` and `PushLinux` (`Tiberius`) run.
- **Today's selection:** for a list, the first entry whose `platform.os` is set and not `unknown`. Verified on 2026-12-15:
  - `ukhoacr` `windows/k8s/sig-storage/csi-node-driver-registrar:v2.17.0` is a `manifest.list.v2` whose first entry is `linux/amd64`, so it was promoted as Linux.
  - `smbplugin:v1.20.4-windows-hp` lists only `windows/amd64`, so it was promoted as Windows.
- **Checkout:** the root pipelines live in this repository, so the `Detect` job's implicit `checkout: self` makes `$(Build.SourcesDirectory)/scripts/container/Select-ImagePlatform.ps1` available.
- **Pester:** the factory workstation has Pester 4.10, so the tests use syntax that works on Pester 4 and 5 (`Describe`/`It`/`Should -Be`/`Should -Throw`).

## Constitution Check

`.specify/memory/constitution.md` is an unfilled template, so there are no repository principles to check against. The factory's rules apply instead: test first, PowerShell 7, and no secrets in the script or its logs.

## Project Structure

### Documentation (this feature)

```text
specs/323695-install-smb-csi-driver/
├── pbi-brief.md
├── spec.md
├── plan.md
├── tasks.md
└── assertions/
    └── Select-ImagePlatform.Tests.ps1
```

### Source Code (this repository)

```text
scripts/container/Select-ImagePlatform.ps1   # new: pure selection rule
templates/steps/detect-platform.yml          # calls the script in both manifest paths
README.md                                    # windows/ routing
```

## Verification

- **T002, before T003:** `Invoke-Pester -Script specs/323695-install-smb-csi-driver/assertions/Select-ImagePlatform.Tests.ps1`. It fails first because the script is missing. Cases:
  - a `windows/` list with Linux first gives `windows`;
  - a `windows/` list with no Windows entry throws;
  - a `windows/` Windows-only list gives `windows`;
  - a list outside `windows/` gives its first runnable entry;
  - `unknown` entries are ignored;
  - a list with no runnable entries skips;
  - `subject` skips;
  - a single-platform manifest uses the config OS;
  - a referrer tag with no OS skips;
  - an unclassifiable artifact falls back to `linux`.
- **T004, before T005:** the same test file gains static checks:
  - `detect-platform.yml` calls `Select-ImagePlatform.ps1` from both the `az` and the REST paths and still sets `os` and `skip` with `isOutput=true`;
  - no inline `Select-Object -First 1` platform selection is left;
  - the README mentions the `windows/` rule;
  - the YAML parses (ConvertFrom-Yaml, else `yq`, else fail).
- **Regression comparison (not a gate):** [tests/README.md](tests/README.md) replays the detect step at the pre-PR commit and the PR head against every ukhoacr tag (257 on 2026-12-15) on both the `az` and REST paths, plus positive controls. All tags were unchanged; results are in `tests/results/`.
- **Live:** master assumption 0009 after U017 and U018, using platform-bootstrap `Test-WindowsRegistrarImage.ps1`.

## Complexity Tracking

None. Extracting the rule into a script is the smallest change that can be unit-tested; the inline YAML script cannot be tested outside a pipeline run.
