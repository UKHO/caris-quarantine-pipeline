# Feature Specification: Quarantine pipeline documentation review

**Feature Branch**: `325913-review-rationalise-kubernetes-platform-docs`

**Created**: 2026-12-02

**Status**: Draft

**Source PBI**: Azure DevOps #325913

**Input**: PBI #325913; see `pbi-brief.md` and the master spec in `platform-operations`.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Accurate pipeline documentation (Priority: P1)

As a platform engineer, I need pipeline documentation to match the implemented promotion flow so that setup and validation instructions are reliable.

**Why this priority**: The current README contains conflicting registry and Helm descriptions.

**Independent Test**: Compare the corrected README with the registry variables and container and Helm templates; verify Markdown links and the `SECURITY.md` review.

**Acceptance Scenarios**:

1. **Given** the current pipeline templates, **When** the README describes destinations and Helm promotion, **Then** it matches the implemented stages, registries and version handling.
2. **Given** `SECURITY.md`, **When** it is reviewed, **Then** errors are corrected and unresolved gaps are recorded.

### Edge Cases

Container and Helm promotion do not necessarily use the same version suffix. Historical registry names must not be presented as active destinations.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Correct the README against the current pipeline implementation, including setup, permissions, artifact naming and validation guidance.
- **FR-002**: Review `SECURITY.md` for accuracy and overlap; record unresolved gaps without exposing secrets.
- **FR-003**: Do not change pipeline behaviour or runtime configuration.

### Cross-repository dependencies

| Depends on | Repository | Why |
|---|---|---|
| M002 assessment | `platform-operations` | Records the review findings |
| M017 | `caris-platform-docs` | Consolidates the resulting gaps |

## Success Criteria *(mandatory)*

- **SC-001**: Assertions and review show the documented active destinations and promotion flows match the templates.
- **SC-002**: README links resolve and the review outcome and gaps are available for M017.

## Considerations

| Area | Outcome |
|---|---|
| Documentation | Correct README and review `SECURITY.md` |
| ADRs | None — no architecture decision changes |
| Runbooks | None — no operational procedure is introduced |
| Other NFRs | No secrets or deployed behaviour change; rollback by reverting the PR |

## Assumptions

The checked-out pipeline templates reflect the intended implementation; verify claims against them before editing.
