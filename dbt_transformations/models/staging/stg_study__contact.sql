
with source_data as (
    select * from {{ source('cam', 'study_contact') }}
),

renamed as (
    select
        -- join key
        study_study_id::text as study_id,

        -- joins to investigator table (investigator_id)
        contact_id::integer as contact_id

    from source_data
)

select * from renamed
