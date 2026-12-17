
{% set meta_extensions = config.meta_get('include', {}) %}
{% set system_prefix = meta_extensions.get('system_prefix') %}
{% if system_prefix is none %}
  {{ exceptions.raise_compiler_error("stg_study: meta.include.system_prefix is required") }}
{% endif %}
{% set global_id_prefix = meta_extensions.get('global_id_prefix') %}

with source_data as (
    select * FROM {{ source('cam', 'study') }}
),

renamed as (
    select

        -- Global ID
        study_id::text as id,
        -- join key for all sibling staging models
        study_id::text as study_id,

        -- Identifier system strings, computed from model's meta config rather
        -- than a source column.
        '{{ global_id_prefix }}' || study_id as study_id_system,
        '{{ system_prefix }}' || study_short_name as short_name_system,
        '{{ system_prefix }}' || study_code || '/researchstudy' as study_code_system,

        -- access policy associated with the study itself
        access_policy_id::text as access_policy_id,

        -- global ID associated with the parent
        -- ResearchStudy.partOf
        parent_study::text as part_of,

        -- ResearchStudy.title
        study_title::text as title,

        study_short_name::text as short_name,
        -- ResearchStudy.identifier[n].value (short-name system)

        study_code::text as study_code,
        -- ResearchStudy.identifier[n].value (study_code system)

        acknowledgments::text as acknowledgments,
        -- FHIR: extension url TODO (acknowledgments extension)

        website::text as website,
        -- FHIR: extension url TODO (website extension)

        study_description::text as description,
        -- FHIR: ResearchStudy.description

        citation_statement::text as citation_statement,
        -- FHIR: extension url TODO (citation-statement extension)


        'completed'::text as status,

        do_id::text as do_id
        -- Join key to stg_doi.do_id
    from source_data
)

select * from renamed
