# Plan: CAM warehouse → dbt → FHIR

How this repo turns the Common Access Model (CAM) warehouse into FHIR JSON, and
how to build it step by step against cam-factory's test data. It assumes no
prior dbt experience. Every SQL example here has been run against the `tiny`
fixtures.

```
CAM warehouse tables            this dbt project (dbt_transformations/)
schema dev_include_access   →   staging        →  intermediate     →  marts
(fixtures: just load <p>)       stg_<resource>     int_*               fhir_<resource>
source('cam', '<table>')        thin, typed        joins, codings      one row per FHIR resource
                                (views)            (views)             (tables, jsonb)
                                         built in schema dev_include_fhir
```

**Where things stand**

| Piece | Status |
|---|---|
| Local Postgres shared with cam-factory, fixtures for 3 profiles | done (`just load <profile>`) |
| Generated CAM sources + their tests (`models/cam/common_access_model_sources.yml`) | done; 589 tests pass on `tiny` and `debug` |
| Custom generic tests and `dbt_utils` | done (`tests/generic/format_tests.sql`, `packages.yml`) |
| Separate source and model schemas | done (`dev_include_access` / `dev_include_fhir`) |
| `stg_consent`, `stg_consent__data_use_modifier` | done |
| Everything from §6 on | to do |

---

## 0. Ten minutes of dbt background

- A dbt **project** is a folder with a `dbt_project.yml` and SQL files. Here it's
  `dbt_transformations/`. Each `.sql` file under `models/` is a **model**: one
  `SELECT` statement. dbt wraps it in `CREATE VIEW` or `CREATE TABLE` for you.
- `{{ source('cam', 'subject') }}` refers to a raw table declared in a sources
  YAML file. `{{ ref('stg_patient') }}` refers to another model. dbt reads these
  calls to work out the build order (the DAG), so you never order things by hand.
- **Tests** come in two kinds. Generic tests are declared in YAML under
  `data_tests:` (`unique`, `not_null`, `relationships`, `accepted_values`, and
  our own in `tests/generic/`). Singular tests are SQL files in `tests/` that
  **pass when they return zero rows**.
- **Seeds** are small CSV files in `seeds/` that `dbt seed` loads as tables. Use
  them for hand-written mapping tables, never for the test data itself.
- **Jinja** (`{{ }}`, `{% %}`) runs before the SQL is sent. **Macros** are Jinja
  functions in `macros/`.
- **Commands** (the `just` recipes in §9 wrap them):

  | Command | Does |
  |---|---|
  | `dbt debug` | checks the connection |
  | `dbt deps` | installs packages (`dbt_utils`) |
  | `dbt seed` | loads the CSVs in `seeds/` |
  | `dbt run` | builds the models |
  | `dbt test` | runs the tests |
  | `dbt build` | seeds, runs and tests, in DAG order |
  | `dbt docs generate && dbt docs serve` | a browsable DAG and column docs |

- **Further reading:** the "Quickstart for dbt Core" guide, and the dbt docs
  pages on sources, data tests, seeds, Jinja/macros and model contracts.

---

## 1. One-time setup

Needs [uv](https://docs.astral.sh/uv/), [just](https://just.systems/) ≥ 1.51 and
Docker.

```sh
just setup        # uv sync (dbt-core 1.12, dbt-postgres 1.11, sqlfluff) + start Postgres
just dbt-deps     # dbt_utils into dbt_transformations/dbt_packages (pinned in package-lock.yml)
just load tiny    # download the tiny fixtures and load them into cam_dbt_tiny
just dbt-debug    # "All checks passed!"
```

Postgres is the `cam-testdata-pg` container that cam-factory also uses
(Postgres 18.6, trust auth, `localhost:5432`). `just pg-up` creates or starts
it, so it doesn't matter which repo you run first. cam-factory owns the
`cam_testdata_*` databases; this repo only touches `cam_dbt_*`.

**Connection settings** come from the environment. `dbt_transformations/profiles.yml`
reads `DBT_PG_*` and `DBT_SCHEMA_NAME`, which the justfile sets: from `.env`
(`INCLUDEWAREHOUSE_HOST`, `_PORT`, `_USERNAME`, `_PASSWORD`, `_DATABASE`,
`_SCHEMA_NAME`) when those are set, otherwise the local fixture database. So to
point at a real warehouse, fill in `.env`; nothing in the project changes.

---

## 2. Where things live

| Path | What |
|---|---|
| `config/dev.yaml` | URLs of the CAM release (`model.cam`) and of each fixture profile's data, and the SQL dump inside each |
| `fixtures/<profile>/` | downloaded fixtures (gitignored; `just fixtures <profile>` replaces them) |
| `scripts/dbtmodel.py` | pulls the generated sources file from the CAM release (`just dbt-model`) |
| `dbt_transformations/models/cam/` | `common_access_model_sources.yml`, generated; **never edit it** |
| `dbt_transformations/models/staging/` | `stg_*` models + a `.yml` per model |
| `dbt_transformations/models/intermediate/`, `marts/fhir/` | to come (§5) |
| `dbt_transformations/macros/` | `regex_match` (Postgres/DuckDB dispatch), and your macros |
| `dbt_transformations/tests/generic/` | the generic tests the generated file uses |

**Two schemas, never mixed:**

| | Schema | Set by |
|---|---|---|
| CAM tables (source) | `dev_include_access` | `ACCESS_MODEL_SCHEMA`; reaches dbt as `--vars '{cam_schema: …}'` |
| this project's models | `dev_include_fhir` | `DBT_SCHEMA_NAME` (`INCLUDEWAREHOUSE_SCHEMA_NAME`) |

Reloading fixtures replaces only the source schema, and dropping the model
schema never touches the data.

**Fixture profiles** (`config/dev.yaml`), each in its own database `cam_dbt_<profile>`:

| Profile | cam-factory data | Size | Use |
|---|---|---|---|
| `tiny` | `tiny` (from the release tag's source) | ~380 rows, every edge case once | develop; every row is described in `SCENARIO_TINY.md` |
| `debug` | `small` (release asset) | ~2,500 rows, every assay type | second check, more combinations |
| `integration` | `portal` (release asset) | ~75,000 rows | performance, FHIR validation |

`CAM_FIXTURE_PROFILE=debug just dbt-build` runs any recipe against another profile.

---

## 3. Load the test data

```sh
just load tiny      # or: just load debug / just load integration
```

This downloads the profile's archive into `fixtures/<profile>/`, drops and
recreates `cam_dbt_<profile>`, loads the SQL dump, and renames its schema from
`cam` to `dev_include_access`. Rerun it whenever there's a new data release; it
never touches `dev_include_fhir`, but rebuild your models afterwards.

The dump is in the **warehouse shape**, the same one dbt builds the real
warehouse in:

- table and column names are the LinkML SQL generator's, **lowercased**, with
  underscores kept: class `AccessPolicy` → table `accesspolicy`; multivalued
  slot `Demographics.race` → join table `demographics_race`, whose owner column
  is `demographics_subject_id`. No quoting anywhere;
- enumerations are `text`, and there are **no foreign keys** (the data still
  satisfies them; cam-factory checks every FK and enum before exporting);
- booleans are real `boolean`s (`is_paired_end`); integers and floats are typed.

**The answer key** comes with each profile. Use it to check your output:

| File | Has |
|---|---|
| `fixtures/tiny/output/tiny/manifest.json` (`fixtures/debug/manifest.json`, …) | `fhir_counts_by_prefix` (how many of each resource to produce), row counts, model version |
| `fixtures/tiny/output/tiny/id_map.csv` | every readable handle (`tiny/Subject/trio1-proband`) → its ID |
| `fixtures/tiny/docs/SCENARIO_TINY.md` | the cast: who is who, what each record exercises |
| `fixtures/tiny/docs/PORTAL.md` | table overview, coded columns, ID prefix → FHIR resource |

---

## 4. The CAM sources and their tests

The sources file is generated by the-caddie's `gen-dbtmodel` with each CAM
release, and ships in the release's `project-artifacts.zip` next to a
`_models.yml` twin for the data engineer's project. To update it, change the
version in `config/dev.yaml` (`model.cam.url`) and run:

```sh
just dbt-model           # -> dbt_transformations/models/cam/common_access_model_sources.yml
```

It declares source **`cam`** with every table and column (with `data_type`), and
tests inferred from the model: `not_null`, `unique`, `accepted_values` for
enums, `relationships` for what would be FKs, composite keys
(`dbt_utils.unique_combination_of_columns`) on join tables, and format checks.
Its schema is `{{ var('cam_schema', 'dev_include_access') }}`.

The format checks are generic tests this project defines in
`tests/generic/format_tests.sql`:

| Test | Passes when |
|---|---|
| `curie_format` | `prefix:local`, not a URI (Concept-ranged columns) |
| `valid_uri_format` | `scheme://…` or a URN (`urn:oid:…`) |
| `uri_or_curie_format` | either |
| `accepted_id_prefix(prefixes)` | the ID starts with one of the `xx-` prefixes |

Run them:

```sh
just dbt-test-sources    # dbt test --select "source:cam"
```

**Expect 589 passes** on `tiny` and `debug`. A failure means one of three things;
work out which before working around it:

- the data is wrong: report it to cam-factory (an issue, or `docs/MODEL_ISSUES.md` there);
- the generated test is stricter than the model: report it to the-caddie;
- our generic test is wrong. That has happened: `valid_uri_format` first
  rejected `urn:oid:2.16.840.1.113883.6.238`, the real FHIR system for CDC
  race and ethnicity.

Then look at the graph once: `cd dbt_transformations && uv run dbt docs generate && uv run dbt docs serve`.

---

## 5. Conventions

**Layout and names**

```
models/
  cam/                     generated sources (don't edit)
  staging/                 stg_<resource>.sql            one per CAM table, views
                           stg_<resource>__<slot>.sql    its join tables
  intermediate/            int_<what>.sql                joins, unions, codings, views
  marts/fhir/              fhir_<resource>.sql           one row per FHIR resource, tables
seeds/                     map_<from>_to_<to>.csv        hand-written code mappings
macros/                    reference.sql, json helpers
tests/                     assert_<what>.sql             singular tests
tests/generic/             generic tests
```

Staging models are named after the FHIR resource their table mainly feeds
(`stg_consent` ← `accesspolicy`), like `stg_consent` already is. Tables that
feed many resources keep their own name (`stg_concept`, `stg_vocabulary`).

When you add the first intermediate and mart models, add their folders to
`dbt_project.yml` (dbt warns about config for folders that hold no models):

```yaml
models:
  cam_fhir_etl:
    staging:
      +materialized: view
    intermediate:
      +materialized: view
    marts:
      +materialized: table
```

**Staging rules** (see `stg_consent.sql`):

- one source table in, one row per source row out: no joins, no filters;
- select columns explicitly and **cast every one** (`subject_id::text`), so the
  types are ours and not whatever the warehouse loader chose;
- rename join-table owner columns to the plain key (`demographics_subject_id` →
  `subject_id`);
- comment each column with the FHIR element it feeds.

**Every model gets a `.yml`** next to it, with a description and tests:
`unique` + `not_null` on keys, `relationships` back to the parent. Use
`data_tests:` and put test arguments under `arguments:`, as the generated file does.

**Lint** with `just lint` (sqlfluff, configured in `.sqlfluff`).

---

## 6. Build it, one resource at a time

Each step: staging models it needs → intermediate (if any) → mart → its tests
→ `just dbt-build --select +fhir_<resource>` (the `+` builds everything upstream)
→ spot-check two rows against `SCENARIO_TINY.md`.

### 6.1 Codings: the intermediate model everything uses

Every coded value in CAM is a CURIE. Its display is in `concept`, its FHIR
system URL in `vocabulary.fhir_system`. Build the Coding once. First the two
staging models:

```sql
-- models/staging/stg_concept.sql
select
  concept_curie::text     as concept_curie,
  vocabulary_prefix::text as vocabulary_prefix,
  concept_code::text      as concept_code,
  display::text           as display
from {{ source('cam', 'concept') }}
```

```sql
-- models/staging/stg_vocabulary.sql
select
  vocabulary_prefix::text as vocabulary_prefix,
  fhir_system::text       as fhir_system
from {{ source('cam', 'vocabulary') }}
```

```sql
-- models/intermediate/int_concept_coding.sql
-- curie -> FHIR Coding {system, code, display}. Left-join any curie column here.
select
  c.concept_curie,
  jsonb_strip_nulls(jsonb_build_object(
    'system',  v.fhir_system,
    'code',    c.concept_code,
    'display', c.display
  )) as coding
from {{ ref('stg_concept') }} as c
left join {{ ref('stg_vocabulary') }} as v
  on v.vocabulary_prefix = c.vocabulary_prefix
```

All three kinds of coded column resolve through this: FK to Concept, enum, and
plain-text CURIE (cam-factory guarantees every one has a Concept row).
**Exceptions:** `study_program` holds full URIs, and `*_external_id` are
identifiers. Don't join those.

> **Decision for you:** `concept_code` is the local part (`0008608`). Some
> systems expect the full CURIE as the code (`MONDO:0008608`). Settle it per
> system, in this one model.

### 6.2 Consent (`co`): already staged

`stg_consent` and `stg_consent__data_use_modifier` exist. In R4,
`Consent.provision.purpose` is a list of **Codings**; the permission comes
first, then the modifiers. The disease limitation is a CodeableConcept in
`provision.code`:

```sql
-- models/marts/fhir/fhir_consent.sql
with consent as (select * from {{ ref('stg_consent') }}),
coding as (select * from {{ ref('int_concept_coding') }}),
modifiers as (
  select m.access_policy_id,
         jsonb_agg(c.coding order by m.data_use_modifier) as purposes  -- purpose is Coding[]
  from {{ ref('stg_consent__data_use_modifier') }} as m
  left join coding as c on c.concept_curie = m.data_use_modifier
  group by m.access_policy_id
)

select
  co.id,
  jsonb_strip_nulls(jsonb_build_object(
    'resourceType', 'Consent',
    'id',           co.id,
    'status',       'active',
    'provision', jsonb_build_object(
      'purpose',
        jsonb_build_array(perm.coding) || coalesce(m.purposes, '[]'::jsonb),
      'code',
        case when dl.coding is not null
             then jsonb_build_array(jsonb_build_object('coding', jsonb_build_array(dl.coding))) end
    )
  )) as resource
from consent as co
left join coding as perm on perm.concept_curie = co.data_use_permission
left join coding as dl on dl.concept_curie = co.disease_limitation_concept
left join modifiers as m on m.access_policy_id = co.access_policy_id
```

**Check (tiny):** `co-ajdm9fyxxz` has purposes DUO:0000007 (disease specific
research) then DUO:0000021, and `provision.code` Down syndrome (MONDO). The two
open policies have DUO:0000042, and one of them also has DUO:0000045. Still
open: `scope`, `category`, `patient` (Consent here is a study-level policy, not
a patient's), and extensions for `disease_limitation_source_code` / `_text`,
`access_description`, `website`.

### 6.3 Patient (`pt`)

Every Subject becomes a Patient, Non-Participants included (tiny: 5 Patients,
4 with Demographics). Staging, one model per table:

```sql
-- models/staging/stg_patient.sql            (subject)
select
  subject_id::text       as id,
  subject_id::text       as subject_id,
  subject_type::text     as subject_type,
  organism_type::text    as organism_type,
  study_id::text         as study_id,
  access_policy_id::text as access_policy_id
from {{ source('cam', 'subject') }}
```

```sql
-- models/staging/stg_patient__demographics.sql   (1:1 with subject, shares subject_id)
select
  subject_id::text   as subject_id,
  sex::text          as sex,
  ethnicity::text    as ethnicity,
  vital_status::text as vital_status,
  age_at_last_vital_status::integer as age_at_last_vital_status
from {{ source('cam', 'demographics') }}
```

```sql
-- models/staging/stg_patient__race.sql           (multivalued Demographics.race)
select
  demographics_subject_id::text as subject_id,
  race_concept_curie::text      as race
from {{ source('cam', 'demographics_race') }}
```

```sql
-- models/staging/stg_patient__external_id.sql
select
  subject_subject_id::text as subject_id,
  external_id::text        as external_id
from {{ source('cam', 'subject_external_id') }}
```

`Patient.gender` is a fixed FHIR code set, not a Coding, so map it with a seed
(the first line is the header; no comments):

```csv
sex,fhir_gender
snomedct:248152002,female
snomedct:248153007,male
snomedct:261665006,unknown
```

saved as `seeds/map_sex_to_fhir_gender.csv`. Then the mart:

```sql
-- models/marts/fhir/fhir_patient.sql
with patient as (select * from {{ ref('stg_patient') }}),
demo as (select * from {{ ref('stg_patient__demographics') }}),
gender as (select * from {{ ref('map_sex_to_fhir_gender') }}),
identifiers as (
  select subject_id,
         jsonb_agg(jsonb_build_object('value', external_id) order by external_id) as identifier
  from {{ ref('stg_patient__external_id') }}
  group by subject_id
)

select
  p.id,
  jsonb_strip_nulls(jsonb_build_object(
    'resourceType',    'Patient',
    'id',              p.id,
    'identifier',      i.identifier,
    'gender',          g.fhir_gender,
    'deceasedBoolean', case when d.vital_status = 'snomedct:419099009' then true end
    -- next: race/ethnicity extensions from stg_patient__race + int_concept_coding
  )) as resource
from patient as p
left join demo as d on d.subject_id = p.subject_id
left join identifiers as i on i.subject_id = p.subject_id
left join gender as g on g.sex = d.sex
```

**Check (tiny):** `pt-0u4gl52nuc` (trio1-proband) is female; `pt-at6m2ta7nf`
(trio1-sibling, a Non-Participant) has an identifier but no gender.

References between resources use the CAM IDs. Put this in `macros/reference.sql`
and use it everywhere:

```sql
{#- FHIR Reference to another resource by its CAM ID, or null. -#}
{% macro reference(resource_type, id_column) -%}
  case when {{ id_column }} is not null
       then jsonb_build_object('reference', '{{ resource_type }}/' || {{ id_column }}) end
{%- endmacro %}
```

e.g. `'subject', {{ reference('Patient', 's.subject_id') }}` in a Specimen.

### 6.4 DiagnosticReport (`di`): four tables, one resource

Since CAM 0.3, `Assay` has three `is_a` subclasses, and each class is its **own
table** with Assay's columns plus its own: `assay`, `sequencingassay`,
`genomicsassay` (WGS/WXS), `transcriptomicsassay` (RNA-seq). An assay is in
exactly one of them, so union them before anything else:

```sql
-- models/intermediate/int_assay.sql
{% set assay_tables = {
    'assay': 'Assay',
    'sequencingassay': 'SequencingAssay',
    'genomicsassay': 'GenomicsAssay',
    'transcriptomicsassay': 'TranscriptomicsAssay',
} %}
{% for table, cls in assay_tables.items() %}
select
  assay_id::text               as assay_id,
  '{{ cls }}'::text            as assay_class,
  assay_type::text             as assay_type,
  activity_definition_id::text as activity_definition_id,
  study_id::text               as study_id,
  access_policy_id::text       as access_policy_id
from {{ source('cam', table) }}
{% if not loop.last %}union all{% endif %}
{% endfor %}
```

Do the same for each assay's `*_subject_id`, `*_sample_id` and `*_file_id`
join tables (`int_assay_subject`, …). The sequencing columns (platform,
strategy, reads, depth, flow cell, …) exist only on the three sequencing
tables. Join them from staging models of those tables when you build their
FHIR representation (Observations or extensions: a decision to make).
Tiny has 6: one plain, three genomics (a WGS trio), one transcriptomics, one
long-read. Debug (small) has 46: 25 genomics, 10 RNA-seq, 3 long-read and
8 SNP-array (plain Assay).

---

## 7. Tests against the answer key

**Resource counts.** Put each profile's `fhir_counts_by_prefix` in
`dbt_project.yml`, keyed by database, since each fixture profile has its own
(data release `data-v0.3.1`):

```yaml
vars:
  cam_schema: dev_include_access
  expected_fhir_counts:
    cam_dbt_tiny:  {ad: 3, bs: 6, co: 3, di: 6, dr: 5, en: 5, fm: 3, gr: 1, ls: 1, ob: 6, or: 1, pd: 2, pn: 1, pt: 5, sd: 3}
    cam_dbt_debug: {ad: 12, bs: 67, co: 3, di: 46, dr: 52, en: 128, fm: 28, gr: 24, ls: 2, ob: 97, or: 2, pd: 4, pn: 4, pt: 54, sd: 3}
```

Regenerate a line after a data release:

```sh
python -c "import json,sys; print(json.load(open(sys.argv[1]))['fhir_counts_by_prefix'])" fixtures/debug/manifest.json
```

One singular test per mart. Databases without an entry (the real warehouse)
skip it:

```sql
-- tests/assert_fhir_patient_count.sql
{% set expected = var('expected_fhir_counts', {}).get(target.dbname, {}) %}
{% if 'pt' in expected %}
select count(*) as actual
from {{ ref('fhir_patient') }}
having count(*) <> {{ expected['pt'] }}
{% else %}
select 1 as skipped where false
{% endif %}
```

**Generic tests on every mart** (`models/marts/fhir/_fhir.yml`): `unique` and
`not_null` on `id`; `relationships` from each reference ID to its target mart
(a Specimen's subject must exist in `fhir_patient`); `accepted_values` on
`resource->>'resourceType'` via a model-level test or a `resource_type` column.

**Spot checks** against `SCENARIO_TINY.md` catch what counts can't: wrong
codes, a missing modifier, a reference to the wrong patient.

**Later**, outside dbt: validate the JSON against the FHIR profiles your server
loads (e.g. export with `scripts/plume.py` and run the HL7 validator).

---

## 8. Order of resources

| # | FHIR resource (prefix) | From (warehouse tables) | Adds |
|---|---|---|---|
| 1 | Consent (`co`) | `accesspolicy`, `accesspolicy_data_use_modifier` | DUO codings, multivalued modifiers, disease limitation concept |
| 2 | Patient (`pt`) | `subject`, `demographics`, `demographics_race`, `subject_external_id` | seeds, identifiers, Non-Participants |
| 3 | ResearchStudy (`sd`) | `study`, `studymetadata` + its join tables, `study_program` | URIs vs CURIEs, `parent_study`, the Farm umbrella study |
| 4 | Observation (`ob`) | `subjectassertion`, `_concept`, `_value_concept` | present/absent vs `value_number` + UCUM unit, optional encounter |
| 5 | Encounter (`en`) | `encounter` | ages in **days** |
| 6 | Specimen (`bs`) | `sample`, `biospecimencollection`, `aliquot` | parent specimen, collection, `age_at_collection` in **years** |
| 7 | DocumentReference (`dr`) | `file`, `file_hash` → `hashdigest`, `file_subject_id`, `file_sample_id` | many subjects per file, hashes, `file_content_access_policy_id` (content vs metadata policy: security labels?) |
| 8 | DiagnosticReport (`di`) | `int_assay` over the four assay tables + their join tables | the union (§6.4); sequencing details |
| 9 | Group (`gr`) + FamilyMemberHistory (`fm`) | `family`, `familymembership`, `familyrelationship` | direction: `family_member_id <relation> subject_id` |
| 10 | Person (`pn`) | `person`, `person_subject_id` | links across studies; debug has two-subject Persons |
| 11 | PlanDefinition (`pd`), ActivityDefinition (`ad`), Organization (`or`), List (`ls`) | `encounterdefinition`, `activitydefinition`, `virtualbiorepository`, `dataset` | the smaller ones |

---

## 9. Scale up

1. **debug** (cam-factory's small): `just load debug`, then
   `CAM_FIXTURE_PROFILE=debug just dbt-build`. It adds returning participants
   (two-subject Persons), more families, all four assay types with their files,
   and Illumina flow cell/lane values.
2. **integration** (portal, ~75,000 rows): finds slow models. Marts are tables;
   add indexes on join keys with a `post_hook` if needed.
3. **The real warehouse:** fill in `.env` (`INCLUDEWAREHOUSE_*`), set
   `ACCESS_MODEL_SCHEMA` to the warehouse's CAM schema, and run the same project.
   INCLUDE and Kids First are separate schemas in one Postgres database, so
   each is a different `ACCESS_MODEL_SCHEMA` (and `INCLUDEWAREHOUSE_SCHEMA_NAME`
   for the output).

---

## 10. DuckDB (ACR on Terra)

ACR's warehouse is DuckDB, so the same models must run there. Prepare for it
from the start; porting later costs more.

1. **Isolate dialect differences in macros.** `macros/regex_match.sql` is the
   pattern: one macro, a `default__` (Postgres) and a `duckdb__` version, chosen
   by `adapter.dispatch`. The format tests use it, and they pass on both. Do the
   same for the JSON functions before writing many marts:

   | Postgres | DuckDB (`json` extension) |
   |---|---|
   | `jsonb_build_object(k, v, …)` | `json_object(k, v, …)` |
   | `jsonb_build_array(…)` | `json_array(…)` |
   | `jsonb_agg(x order by y)` | `to_json(list(x order by y))` |
   | `jsonb_strip_nulls(j)` | **none**: DuckDB keeps `"b": null`. Needs a macro (e.g. build objects only from non-null pairs) |
   | `a \|\| b` on `jsonb` arrays | `list_concat` before `to_json` |
   | `x::jsonb`, `->>` | `x::json`, `->>` |

   Write marts with `{{ json_object(...) }}` and friends from the first one.
2. **Profile:** add `dbt-duckdb` to `pyproject.toml` and a `duckdb` output to
   `profiles.yml` (`type: duckdb`, `path: fixtures/<profile>.duckdb`).
3. **Load the fixtures** from the CSVs (no `.duckdb` file is shipped). Read
   everything as text. Staging casts every column anyway:

   ```python
   import duckdb, pathlib
   con = duckdb.connect("fixtures/tiny.duckdb")
   con.execute("create schema if not exists dev_include_access")
   for f in sorted(pathlib.Path("fixtures/tiny/output/tiny/csv").glob("*.csv")):
       con.execute(f"create or replace table dev_include_access.{f.stem} as "
                   "select * from read_csv(?, header = true, all_varchar = true)", [str(f)])
   ```

   (CSV: empty field = NULL, booleans `true`/`false`.) With that, the generated
   source tests pass on DuckDB too (589/589 on tiny).

---

## 11. Gotchas in this data

- **Names:** all lowercase, underscores kept: `studymetadata_study_design`,
  owner column `studymetadata_study_id`. `Any` and `Record_external_id` don't exist.
- **Assays:** four tables, one resource type (§6.4).
- **AccessPolicy:** `data_use_modifier` is a join table; the disease limitation
  is three columns: a Concept CURIE plus the source's own code and text.
- **Files:** `file_content_access_policy_id` (the content's policy) can differ
  from `access_policy_id` (the metadata's). In the fixtures they're equal.
- **Ages:** every `age_*` column is integer **days**, except
  `biospecimencollection.age_at_collection`, decimal **years**.
- **NULL vs empty:** the data never contains `''`; empty means NULL.
- **The Farm** is a Study row (`study_code` FARM) that only owns Person records:
  no subjects, no study points to it. The manifest counts it in `sd`.
- **Investigators** can serve several studies: don't assume one study per investigator.
- **`do_id`** values are full URIs (`https://doi.org/10.5072/...`).
- **`study_program`** values are URIs, not CURIEs: don't join them to Concept.
- **`quality_scale`** is always NULL (a model issue with its enum); the
  read-group fields hold one value per assay.
- **`file.size`** is a 32-bit integer.
- **Fiction:** the data is fictional and farm-themed; investigators have Faker
  names and `example.org` emails.

---

## 12. What this project assumes about the warehouse

Agreed with the data engineer; if one changes, this project changes:

- tables and columns are the LinkML SQL generator's names, lowercased, unquoted;
- every column has the type in the-caddie's `_models.yml` (`text`, `integer`,
  `double precision`, `boolean`, …); the warehouse project enforces it with
  model contracts;
- the CAM schema name is configurable (`cam_schema`); INCLUDE and Kids First
  are separate schemas;
- the generated source tests pass on the real data (`just dbt-test-sources`).

---

## Command cheat sheet

```sh
just load tiny                          # (re)load raw data into cam_dbt_tiny
just dbt-model                          # pull the CAM release's sources file
just dbt-deps                           # dbt packages
just dbt-debug                          # connection OK?
just dbt-test-sources                   # generated tests on the raw data
just dbt-build                          # everything, in DAG order
just dbt-build --select +fhir_patient   # one resource + upstream + tests
CAM_FIXTURE_PROFILE=debug just dbt-build
just lint                               # sqlfluff
just psql                               # psql on cam_dbt_tiny
cd dbt_transformations && uv run dbt docs generate && uv run dbt docs serve
```
