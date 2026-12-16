-- models/staging/stg_consent__data_use_modifier.sql
-- Stage 1: INCLUDE Access Model -> Consent staging (multivalued slot)
-- FHIR R4 target: Consent.provision.purpose[1..n]
-- LinkML source: AccessPolicy.data_use_modifier (multivalued; join table
-- accesspolicy_data_use_modifier, owner column accesspolicy_access_policy_id)
--
-- One row per (policy, modifier). The Consent mart aggregates these per policy.

with source as (
  select * from {{ source('cam', 'accesspolicy_data_use_modifier') }}
),

renamed as (
  select
    source.accesspolicy_access_policy_id::text as access_policy_id,
    -- join key to stg_consent.access_policy_id

    source.data_use_modifier::text as data_use_modifier
    -- DUO modifier CURIE, e.g. "DUO:0000021" (ethics approval required)

  from source
)

select * from renamed
