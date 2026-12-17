# 0001: Skipping Study Metadata

- **status**
  - [x] Proposed
  - [ ] Accepted
  - [ ] Superceded by
  - [ ] Rejected

* **date** 2026-12-17

## Context

`Proposal: There is no profile currently defined to support study metadata and my understanding is there is no expectation to support anything that isn't explicitly defined in the IG. `

## Decision

``

## Consequences

### **Good**

`Primary benefit and net gain`

### **Bad**

`Trade-offs, limitations and/or resulting tech debt`

## Options Considered

`1) Just skip the content that may exist unside the datawarehouse inside the study_metadata table until the IG has formally been updated. 2) Use plain observations to capture those values. I haven't done a deep dive to determine if the codes necessary for those are already well defined or not. If they are not, that could pose some concerns when trying to retrofit the transforms once the IG has been updated. `
