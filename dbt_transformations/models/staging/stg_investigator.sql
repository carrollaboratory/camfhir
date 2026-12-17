

with source_data as (
    select * from {{ source('cam', 'investigator') }}
),

renamed as (
    select
        -- extension.associated_part.name
        name::text name,
        --
        institution::text institution,
        investigator_title::text investigator_title,
        email::text email,
        access_policy_id::text access_policy_id,
        study_id::text study_id

    from source_data
)

select * from renamed
