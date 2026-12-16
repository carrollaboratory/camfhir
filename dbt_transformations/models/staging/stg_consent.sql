-- models/staging/stg_consent.sql
-- Stage 1: INCLUDE Access Model → Consent staging
-- FHIR R4 target resource: Consent
-- LinkML source class: AccessPolicy (common-access-model)
--
-- One row per AccessPolicy record. All columns that could feed any element of the
-- FHIR Consent resource are present here as plain scalar columns. No FHIR JSON is
-- built at this stage.
--
-- Source: the warehouse table `accesspolicy` (LinkML class name, lowercased).
-- Its schema comes from var('cam_schema'); see dbt_project.yml.
--
-- Multivalued slots live in join tables and get their own staging model:
--   data_use_modifier -> stg_consent__data_use_modifier (one row per policy x modifier)

with source as (
  select * from {{ source('cam', 'accesspolicy') }}
),

renamed as (
  select

    -- ── Identity / Key columns ────────────────────────────────────────────────
    source.access_policy_id::text as id,
    -- FHIR: Consent.id
    -- Dewrangle Global ID; minted before data lands in the access model.

    source.access_policy_id::text as access_policy_id,
    -- FHIR key column (equals id for this model; present on all FHIR models for
    -- cross-resource join support).

    -- ── Access accession (optional) ──────────────────────────────────────────
    source.data_use_accession::text as data_use_accession,
    -- FHIR: Consent.identifier[0].value
    -- A dbGaP phsID or other URI/CURIE identifying the controlled-access portal
    -- entry for this policy.

    -- ── DUO data use permission (required) ───────────────────────────────────
    source.data_use_permission::text as data_use_permission,
    -- FHIR: Consent.provision.purpose[0].code
    -- DUO term CURIE, e.g. "DUO:0000007" (disease-specific research use).
    -- System: http://purl.obolibrary.org/obo/duo.owl

    -- ── DUO data use modifiers: see stg_consent__data_use_modifier ────────────
    -- Multivalued since CAM 0.3 (join table accesspolicy_data_use_modifier).
    -- FHIR: Consent.provision.purpose[1..n].code, aggregated in the mart.

    -- ── Disease limitation (optional; CAM 0.3 split it into three slots) ──────
    -- DUO expresses disease-specific use as DUO:0000007 plus a disease code.
    source.disease_limitation_concept::text as disease_limitation_concept,
    -- FHIR: coded extension or provision.code (TODO: choose); a Concept CURIE,
    -- e.g. MONDO:0008608. Join to Concept/Vocabulary for system + display.
    -- May be assigned second-hand, so keep the source values alongside it.

    source.disease_limitation_source_code::text as disease_limitation_source_code,
    -- The short code as the source wrote it, e.g. a dbGaP consent code "DS-T21-IRB".
    -- FHIR: extension url TODO

    source.disease_limitation_source_text::text as disease_limitation_source_text,
    -- The source's original wording. FHIR: extension url TODO

    -- ── Access description (optional) ─────────────────────────────────────────
    source.access_description::text as access_description,
    -- FHIR: extension url TODO (access-description extension)

    -- ── Website (optional) ────────────────────────────────────────────────────
    source.website::text as website,
    -- FHIR: extension url TODO (website extension)

    -- ── Metadata ──────────────────────────────────────────────────────────────
    'include'::text as _source_system,
    current_timestamp as meta_last_updated

  from source

)

select * from renamed
