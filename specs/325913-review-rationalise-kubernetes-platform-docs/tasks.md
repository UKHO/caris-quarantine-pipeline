---
description: "Task list for PBI 325913 in caris-quarantine-pipeline"
---

# Tasks: Quarantine pipeline documentation review

**Input**: `specs/325913-review-rationalise-kubernetes-platform-docs/`

**Source PBI**: Azure DevOps #325913

**Master tasks**: `platform-operations/specs/325913-review-rationalise-kubernetes-platform-docs/plans/tasks.md`

## Phase 1: Setup

- [ ] T001 Confirm branch `325913-review-rationalise-kubernetes-platform-docs` from `main` and a clean working tree; planned spec files are expected until committed.

## Phase 2: User Story 1 (P1)

- [x] T002 [US1] [M023] Write and run failing assertions for the active registry destinations and Helm promotion descriptions, grounded in the templates.
- [x] T003 [US1] [M023] Correct the README against the templates; review `SECURITY.md`, correct verified errors, and record unresolved gaps in this spec's `review.md` for M017.

## Phase 3: Polish

- [ ] T004 [M023] Run assertions, link and repository checks; push and open a PR to `main` without merging.
