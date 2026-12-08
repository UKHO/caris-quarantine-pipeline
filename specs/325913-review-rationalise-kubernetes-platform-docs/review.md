# Review: Quarantine pipeline documentation

PBI: 325913
Task: M023

## Verified corrections

- `README.md` now names only `globalpreacr.azurecr.io` and `globalliveacr.azurecr.io` as active destinations.
- Setup, permissions, artifact naming and validation guidance describe only the active global registries.
- Container promotion retains the `-snyk-scanned` tag.
- Helm promotion uses `-snyk-scanned` for the chart pushed to Global Pre and the original chart version for Global Live.
- `SECURITY.md` was reviewed and its `confidentially` typo was corrected to `confidentiality`.

## Gaps

- `SECURITY.md` does not document a vulnerability-disclosure process with an acknowledgement/SLA target or a supported-version scope. The repository currently provides only an email report route and these details are not inferable from the pipeline templates, so this review records the gap for M017 rather than inventing policy.
