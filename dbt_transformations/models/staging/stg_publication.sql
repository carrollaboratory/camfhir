
with source_data as (
    select * FROM {{ source('cam', 'publication') }}
),

renamed as (
    select
        -- ID required for joins
        id::integer id,

        -- (for study) Study.relatedArtifact.citation
        bibliographic_reference::text bibliographic_reference,

        -- (for study) Study.relatedArtifact.url
        website::text website,

        -- I suspect these are dead weight for this, but leaving them in
        -- until I have more certainty
        access_policy_id::text access_policy_id,

        -- It is possible we'll actually attach ALL publications even those
        -- that aren't mapped through the study_publication table. If that is
        -- true, then we'll need this
        study_id::text study_id
    from source_data
)

select * from renamed
