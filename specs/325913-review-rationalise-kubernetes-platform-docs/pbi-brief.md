# PBI 325913: Review and rationalise Kubernetes platform documentation

Source: Azure DevOps work item #325913
Master spec: `platform-operations/specs/325913-review-rationalise-kubernetes-platform-docs/`

## Description

Review the quarantine pipeline documentation against its implementation and correct identified errors. Decision 0009 adds this repository after the M002 assessment.

## Acceptance Criteria

- The README accurately describes the registry destinations and container and Helm promotion behaviour implemented by the pipeline.
- `SECURITY.md` is reviewed for accuracy and overlap; identified errors are corrected and gaps recorded.
- Documentation changes are verified against the implementation and reviewed in a PR.

Other repositories own the ADR relocation and central gap list.

## Threat Model

Incorrect setup or promotion instructions can cause operational errors. Verify claims against current templates; do not read, record or change secret values.

## Things To Consider

The README still mentions four destination registries, while `templates/common-variables.yml` and the promotion templates use the two global registries. Verify Helm version handling as well as container promotion.

## Child Tasks

| ID | Title | State |
|---|---|---|
| 325923 | Review documentation | To Do |

## Linked Repositories

| Repository | Role |
|---|---|
| `caris-quarantine-pipeline` | This repository |
| `platform-operations` | Master plan and M002 assessment |
| `caris-platform-docs` | Central gap list |
