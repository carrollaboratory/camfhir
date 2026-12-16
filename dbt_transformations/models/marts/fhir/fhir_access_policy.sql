-- https://nih-ncpi.github.io/ncpi-fhir-ig-2/StructureDefinition-ncpi-research-access-policy.html
-- resourceType: Concent
--
{{ config(materialized='ephemeral') }}

with consent as (select * from {{ ref('stg_consent') }}),
coding as (select * from {{ ref('int_concept_coding') }}),
modifiers as (
  select m.access_policy_id,
         jsonb_agg(c.coding order by m.data_use_modifier) as purposes  -- purpose is Coding[]
  from {{ ref('stg_consent__data_use_modifier') }} as m
  left join coding as c on c.concept_curie = m.data_use_modifier
  group by m.access_policy_id
),

extension_rows as (

    select
        id as resource_id,
        '{{ model.config.meta.extensions.description }}'::text as url,
        jsonb_build_object('valueMarkdown', access_description) as value_obj
    from consent
    where access_description is not null

    union all

    select
        id as resource_id,
        '{{ model.config.meta.extensions.website }}'::text as url,
        jsonb_build_object('valueUrl', website) as value_obj
    from consent
    where website is not null

),

extensions_agg as (

    select
        resource_id,
        jsonb_agg(
            jsonb_build_object('url', url) || value_obj
            order by url
        ) as extensions
    from extension_rows
    group by resource_id

),

resource_data as (
  select
    co.id::text as id,
    'Consent'::text as resource_type,
    co.access_policy_id::text as access_policy_id,

    jsonb_strip_nulls(
      jsonb_build_object(
        'resourceType', 'Consent',
        'meta', jsonb_build_object(
            'profile', jsonb_build_array( '{{ model.config.meta.profiles.consent }}')
        ),
        'id',           co.id,
        'status',       'active',
        'scope', '{ "coding": [ { "system": "http://hl7.org/fhir/ValueSet/consent-scope", "code": "research", "display": "Research" } ] }'::jsonb,
        'category', '[ { "coding" : [ { "system" : "http://terminology.hl7.org/CodeSystem/consentcategorycodes", "code" : "research", "display" : "Research Information Access" } ] } ]'::jsonb,

        'provision', jsonb_build_object(
          'type', 'permit',
          'purpose', (  select coalesce(jsonb_agg(elem) filter (where elem != 'null'::jsonb), '[]'::jsonb)
              from jsonb_array_elements(
                  jsonb_build_array(perm.coding)
                  || coalesce(m.purposes, '[]'::jsonb)
                  || jsonb_build_array(dl.coding)
              ) as elem
          )
        ),

        'extension', coalesce(ext.extensions, '[]'::jsonb)
      )
    ) as resource
  from consent as co
  left join coding as perm on perm.concept_curie = co.data_use_permission
  left join coding as dl on dl.concept_curie = co.disease_limitation_concept
  left join modifiers as m on m.access_policy_id = co.access_policy_id
  left join extensions_agg as ext
    on co.id = ext.resource_id
)

select
  id,
  resource_type,
  access_policy_id,
  resource
from resource_data
