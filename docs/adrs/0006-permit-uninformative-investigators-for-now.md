# 0006: Permit uninformative investigators for now

- **status**
  - [ ] Proposed
  - [x] Accepted
  - [ ] Superseded by
  - [ ] Rejected

- **date** 2026-12-18

## Context

`For CAM v0.3.1, there is no guarantee that an investigator will have either name or email. How to proceed?`

## Decision

`FHIR doesn't require either name nor telecom. As a result, we can create a valid Practitioner resource that has neither (in fact, it doesn't have to actually have anything other than a resourceType and id...). So, until we have a more thorough investigator model CAM, we will allow the system to create these uninformative resources to accurately reflect the data provided.`

## Consequences

### **Good**

`No complicated extra work, nor non-compliant tests to protect the transforms. We can move forward without waiting for changes in the model to correct the issue and the changes to make their way into the model and existing transformations.`

### **Bad**

`There could be FHIR resources with no meaningful information in them.`

## Options Considered

`Enforcing non-existent rules to block on wonky rows.`
