---
description: "Task list for Install the SMB CSI Driver through Flux for Minikube and AKS (PBI 323695) in caris-quarantine-pipeline"
---

# Tasks: Promote the Windows variant of multi-arch images under `windows/`

**Input**: Design documents from `specs/323695-install-smb-csi-driver/`

**Source PBI**: Azure DevOps #323695

**Master tasks**: `platform-operations/specs/323695-install-smb-csi-driver/plans/tasks.md`

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: The user story the task delivers (US1, US2, …)

---

## Phase 1: Setup

- [x] T001 Confirm branch `323695-install-smb-csi-driver` (created from `main` at a4adf72 during spec-plan) and a clean working tree in caris-quarantine-pipeline

## Phase 2: User Story 1 (P1) — M023

- [x] T002 [US1] Write `assertions/Select-ImagePlatform.Tests.ps1` (Pester 4 and 5 syntax) with the cases in plan.md Verification: the `windows/` rule plus one case for each of today's paths. It must fail first (script missing).
- [x] T003 [US1] Add `scripts/container/Select-ImagePlatform.ps1` (FR-001–FR-003): parameters `-Repository`, `-Tag`, `-Manifest`, `-ConfigOs`; returns `Os`, `Skip`; throws for a `windows/` list with no Windows entry. T002 passes; commit (referencing M023) and push.

## Phase 3: Wire in and document — M024

- [x] T004 [US1] Extend `assertions/Select-ImagePlatform.Tests.ps1` with the static checks in plan.md Verification (both call sites, unchanged `os`/`skip` outputs, no inline first-entry selection, README rule, YAML parses). They must fail first.
- [x] T005 [US1] Make `templates/steps/detect-platform.yml` call the script from both the `az` and the REST paths, keeping its outputs (FR-004). Update the README (FR-005, Troubleshooting line). T004 passes; run `critical-review`; commit and push. Open the PR `323695-install-smb-csi-driver` → `main`: explain the cause, say that only `windows/` lists change, and ask the user to merge (U017), then delete the `ukhoacr` tag and run the import (U018).
