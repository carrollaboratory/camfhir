
with source_data as (
    select * from {{ source('cam', 'study_funding_source') }}
),

renamed as (
    select
        -- join key
        study_study_id::text as study_id,

        -- Study.extension[acknowledgement].value (Markdown)
        funding_source::text as funding_source

    from source_data
)

select * from renamed
