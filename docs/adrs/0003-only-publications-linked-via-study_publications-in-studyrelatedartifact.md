# 0003: Only Publications linked via study_publications in Study.relatedArtifact

- **status**
  - [ ] Proposed
  - [x] Accepted
  - [ ] Superceded by
  - [ ] Rejected

* **date** 2026-12-18

## Context

`Technically, all publications point back to a study, however both Dataset and Study have their respective join tables. Do publications that are attributed to a study's dataset get added to the Study resource's relatedArtifact?`

## Decision

`After chatting with Robert in Slack, it was decided to only capture those Publications that are directly bound to the study through the study_publication join table.`

## Consequences

### **Good**

`Only the publications that are directly attributed to the study and not one of the datasets will be added to the relatedArtifact, which can get very long.`

### **Bad**

`Users will need to consult the study's datasets to find those specific publications.`

## Options Considered

`For study (not dataset), ignoring the study_publication join table altogether and just matching on all publications with a matching study_id column in the publication table.`
