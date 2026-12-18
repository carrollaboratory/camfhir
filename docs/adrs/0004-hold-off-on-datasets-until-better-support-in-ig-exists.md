# 0004: Hold off on datasets until better support in IG exists

- **status**
  - [ ] Proposed
  - [x] Accepted
  - [ ] Superseded by
  - [ ] Rejected

- **date** 2026-12-18

## Context

`INCLUDE does offer a dataset profile in the model forge, it hasn't been considered by the IG Working Group. Do we mimic the approach using vanilla observations or wait until there is real support in the IG.`

## Decision

`This is worth real consideration and organization. Therefore, it is probably unwise to blindly reuse the approach used in INCLUDE without discussing it with the larger group on the likelihood that big changes will be required. As such, we'll hold off on this until there is full support in the IG before supporting datasets.`

## Consequences

### **Good**

1. Quicker MVP release.
2. No risk of major refactor if the final profile is very different from
   approach used in INCLUDE.`

### **Bad**

`Datasets will be completely missing from FHIR after initial release.`

## Options Considered

`We could mimic the INCLUDE approach using vanilla Observation resources.`
