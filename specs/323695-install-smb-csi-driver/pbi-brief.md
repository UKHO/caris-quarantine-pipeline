# PBI 323695: Install the SMB CSI Driver through Flux for Minikube and AKS

Source: Azure DevOps work item #323695
Master spec: `platform-operations/specs/323695-install-smb-csi-driver/`

## Description

Install a pinned `smb.csi.k8s.io` driver through Flux from `platform-bootstrap` on minikube and AKS, with Linux and Windows node plugins on AKS. All images must come from globalliveacr through public-container-registry and this quarantine pipeline.

This repository joined the PBI because of master decision 0011. The Windows node plugin (`csi-smb-node-win`) needs a Windows `csi-node-driver-registrar`. The upstream tag is a multi-arch manifest list, and `templates/steps/detect-platform.yml` picks its first platform (`linux`). So quarantine promoted the Linux variant even for the import under `windows/` (master assumption 0008, failed).

## Acceptance Criteria

Delivered here:

- For a manifest list under `windows/`, quarantine scans and promotes its Windows variant on the Windows pool. If such a list has no Windows entry, Detect fails rather than promoting a Linux image.
- Every other image (single-platform, lists outside `windows/`, referrers and charts) is handled exactly as before.
- The platform choice has Pester tests, and the README describes the routing.

Owned elsewhere: the driver install and its health on DEV (`platform-bootstrap`, M022); the import entries (`public-container-registry`).

## Threat Model

| Threat | Mitigation |
|---|---|
| A Linux image is promoted under `windows/` without anyone noticing | Detect fails for a `windows/` list with no Windows entry. The platform-bootstrap check (`Test-WindowsRegistrarImage.ps1`) reads the promoted config |
| Changing routing for existing images (scan bypass or wrong agent) | The rule applies only to manifest lists under `windows/`. Pester tests pin today's behaviour for every other case. The Snyk scan still runs, and still fails on high severity |
| Script tampering via the pipeline | The script is in this repository and reviewed by PR; it takes only webhook-derived strings and manifest JSON, never secrets |

## Things To Consider

- The pipeline runs from `main` when the ACR webhook fires, so the change can only be proven live after merge (user tasks U017, U018 in the master spec).
- Re-quarantine needs a new push to `ukhoacr`: the user deletes the `windows/k8s/sig-storage/csi-node-driver-registrar:v2.17.0` tag, then runs the import (master decision 0011).

## Child Tasks

| ID | Title | State |
|---|---|---|
| — | No ADO child Task maps to this repository; tracked as master tasks M023–M024 | — |

## Linked Repositories

| Repository | Role |
|---|---|
| `caris-quarantine-pipeline` | This repository |
| `public-container-registry` | Imports the registrar under `windows/` (M019); README wording (M025) |
| `platform-bootstrap` | Consumes `scanned/windows/k8s/sig-storage/csi-node-driver-registrar` (M020, M022) |
