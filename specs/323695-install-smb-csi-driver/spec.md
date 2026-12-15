# Feature Specification: Promote the Windows variant of multi-arch images under `windows/`

**Feature Branch**: `323695-install-smb-csi-driver`

**Created**: 2026-12-15

**Status**: Draft

**Source PBI**: Azure DevOps #323695

**Input**: Azure DevOps PBI #323695 - "Install the SMB CSI Driver through Flux for Minikube and AKS". See `pbi-brief.md` in this directory and the master spec at `platform-operations/specs/323695-install-smb-csi-driver/` (decision 0011).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Windows variant from a multi-arch list (Priority: P1)

As a platform engineer, I import a multi-arch upstream image under `windows/` in `ukhoacr`. Quarantine scans and promotes its Windows variant, so Windows nodes can pull `scanned/windows/...` from globalliveacr.

**Why this priority**: `csi-smb-node-win` on DEV cannot start without a Windows registrar (master U016, decision 0011).

**Independent Test**: The Pester tests in `assertions/Select-ImagePlatform.Tests.ps1` cover the selection rule. The live proof (master assumption 0009) is the promoted image's config: `windows/amd64`.

**Acceptance Scenarios**:

1. **Given** a manifest list under `windows/` whose first entry is `linux/amd64` and which also has `windows/amd64` entries, **When** Detect runs, **Then** `platform.os` is `windows` and `ContainerScanWindows` and `PushWindows` run.
2. **Given** a manifest list under `windows/` with no `windows` entry, **When** Detect runs, **Then** the job fails with a clear message and nothing is promoted.
3. **Given** a manifest list outside `windows/` (for example `k8s/sig-storage/csi-node-driver-registrar`), **When** Detect runs, **Then** `platform.os` is the first runnable entry's OS, as today.

### Edge Cases

- A list under `windows/` whose first entry is already Windows (for example `smbplugin:v1.20.4-windows-hp`): result `windows`, unchanged.
- Entries with `platform.os` `unknown` (attestations) are ignored, as today.
- A list with no runnable entries, a manifest with `subject`, or a `sha256-<digest>` tag with no OS: skip, as today.
- A single-platform manifest: the OS comes from the config blob, as today, under any prefix.
- An unclassifiable artifact: `linux` fallback, as today.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Add `scripts/container/Select-ImagePlatform.ps1`, a pure function of the repository, tag, manifest object and config-blob OS. It returns `Os` and `Skip` and makes no network calls.
- **FR-002**: For a manifest list whose repository starts with `windows/`, return the `windows` OS when a runnable `windows` entry exists; otherwise throw.
- **FR-003**: Every other input returns exactly what `detect-platform.yml` returns today.
- **FR-004**: `templates/steps/detect-platform.yml` keeps fetching the manifest (az, then REST), calls the script in both paths, and sets the same `os` and `skip` output variables. A throw fails the step.
- **FR-005**: The README describes the `windows/` routing in **Container pipeline** and **Agents and networking**.

### Cross-repository dependencies

| Depends on | Repository | Why |
|---|---|---|
| Images imported under `windows/` (M019 registrar entry) | `public-container-registry` | Provides the multi-arch list under `windows/` that this rule routes |
| `Test-WindowsRegistrarImage.ps1`, M022 | `platform-bootstrap` | Live proof after U017 and U018 (master assumption 0009) |

## Success Criteria *(mandatory)*

- **SC-001**: `assertions/Select-ImagePlatform.Tests.ps1` passes: the new `windows/` cases, plus a case for each of today's paths.
- **SC-002**: After U017 and U018, `globalliveacr.azurecr.io/scanned/windows/k8s/sig-storage/csi-node-driver-registrar:v2.17.0-snyk-scanned` has a `windows/amd64` config.
- **SC-003**: `scanned/k8s/sig-storage/csi-node-driver-registrar:v2.17.0-snyk-scanned` (Linux) is unchanged.

## Considerations

| Area | Outcome |
|---|---|
| Documentation | `README.md`: container pipeline routing and the `windows/` rule (FR-005) |
| ADRs | None: a routing fix that makes the documented `windows/` convention (`public-container-registry/README.md:71`) true; no design change |
| Runbooks | None: no runbook folder here. The README's Troubleshooting section gets a line on the new Detect failure |
| Other NFRs | Security: the scan still runs, and it now runs on the right OS. Availability: only `windows/` manifest lists change. Rollback: revert the PR; the next push re-promotes with today's rule |

## Assumptions

- Master 0009: the `NautilusRelease` `ltsc2022` pool pulls the `10.0.20348` variant, the scan passes, and the push is a single-platform `windows/amd64` image.
