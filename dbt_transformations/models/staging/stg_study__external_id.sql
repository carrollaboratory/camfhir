

with source_data as (
    select * from {{ source('cam', 'study_external_id') }}
),

renamed as (
    select
        -- join key
        study_study_id::text as study_id,
        -- the external ID(s)
        external_id::text as external_id

    from source_data
)

select * from renamed
