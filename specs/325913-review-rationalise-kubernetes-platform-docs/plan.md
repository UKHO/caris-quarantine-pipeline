# Implementation Plan: Quarantine pipeline documentation review

**Branch**: `325913-review-rationalise-kubernetes-platform-docs` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Source PBI**: Azure DevOps #325913 | **Master plan**: `platform-operations/specs/325913-review-rationalise-kubernetes-platform-docs/plans/master-plan.md`

## Summary

Correct the README and review `SECURITY.md` against the current pipeline. Record gaps for M017; open a PR to `main`.

## Technical Context

Markdown, PowerShell 7 and Azure DevOps pipeline YAML. The only intended edits are documentation and directly supporting assertions.

## Constitution Check

`.specify/memory/constitution.md` is an unfilled template; it does not establish additional project principles. Apply the factory's test-first and safety rules.

## Project Structure

### Documentation (this feature)

```text
specs/325913-review-rationalise-kubernetes-platform-docs/
  pbi-brief.md
  spec.md
  plan.md
  tasks.md
```

### Source Code (this repository)

`README.md`, `SECURITY.md`, `templates/common-variables.yml`, `templates/container-scan-template.yml`, and `templates/helm-scan-template.yml`.

## Verification

Write checks before the correction and demonstrate failure against the stale README. Compare destinations and Helm pre/live version handling against the templates, check README links, review `SECURITY.md`, and run the applicable repository checks. No pipeline run or cluster change is required.

## Complexity Tracking

None — documentation review only.
