# 0002: Bare Codes as Concept Codes

- **status**
  - [ ] Proposed
  - [x] Accepted
  - [ ] Superseded by
  - [ ] Rejected

- **date** 2026-12-17

## Context

`In the NCPI Whistler days, we had switched over to using curies for Coding.code to match what the people at Kids First were doing, but had originally used bare codes.`

## Decision

`Because there is likely to be a single source of FHIR resource content, it seems safe to rely on the more conventional approach of using bare codes instead of curies for the Coding.code value.`

## Consequences

### **Good**

`This is the more correct way, since the FHIR System serves the same purpose as the Curie Prefix does.`

### **Bad**

`While all current data should be consistent, thanks to a single source of FHIR Resource production, the resources will not be entirely compatible with resources from the old FHIR servers.`

## Options Considered

`There was consideration of using the old approach to keep everything consistent.`
