# 0005: Investigator-fields-name-email-only-for-now

- **status**
  - [ ] Proposed
  - [x] Accepted
  - [ ] Superceded by
  - [ ] Rejected

* **date** 2026-12-18

## Context

`There are some open questions related to investigator fields, title and institution that are unclear how they can properly translate into FHIR. How to handle these: force them in or wait for more clarity with either the model and/or the IG?`

## Decision

`To move forward with v1, we are ignoring those more complicated fields and sticking to name and email only until the issues with the others are resolved.`

## Consequences

### **Good**

`Continue to move forward with a v1 release sooner and no messy work arounds to clean up later.`

### **Bad**

`Two potentially meaningful data points from the model won't make it into the FHIR resources until a later date.`

## Options Considered

`Wedging them into relatedArtifacts or writing an extension to mimic some of what the R4B citation captured.`
