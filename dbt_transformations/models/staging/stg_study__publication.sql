
with source_data as (
    select * from {{ source('cam', 'study_publication') }}
),

renamed as (
    select
        -- join key
        study_study_id::text as study_id,
        -- FK to the stg_publication associated with the study
        publication_id::text as publication_id

    from source_data
)

select * from renamed
