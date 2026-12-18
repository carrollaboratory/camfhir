# 0007: File Size as strings, not integers

- **status**
  - [ ] Proposed
  - [x] Accepted
  - [ ] Superseded by
  - [ ] Rejected

- **date** 2026-12-18

## Context

`FHIR's integer types are at most 32bit, which is too small to handle some large sequencing files. dbt models can change the data type to a big int, but in FHIR, the only option is a lossy approach with quantity and a code indicate megabyte, which has its own issues. How to proceed?`

## Decision

`The easiest approach is to use a string instead of the quantity. Ideally, this should probably be updated in the IG itself, but at the very least, this should work locally.`

## Consequences

### **Good**

`Strings are just sequential lists of digits so they can be a long and ugly as we need. This can then be used to confirm with DRS.`

### **Bad**

`Strings are not exactly the typical expectation for file sizes and will require anyone using it to cast it accordingly.`

## Options Considered

`Quantity with code indicate that the value is gigabytes, megabytes, etc, however, this doesn't allow for accurate representation of the actual number.`
