
with source_data as (
    select * from {{ source('cam', 'study_principal_investigator') }}
),

renamed as (
    select
      -- join key
      study_study_id::text study_id,

      -- foreign key into investigator table (investigator_id)
      principal_investigator_id::integer principal_investigator_id

    from source_data
)

select * from renamed
