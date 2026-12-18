

with source_data as (
    select * from {{ source('cam', 'investigator') }}
),

renamed as (
    select
        -- required for joins
        id::integer id,

        -- extension.associated_party.name
        -- Practitioner.name
        name::text name,

        -- Practioner.telecom[n].value (with system=email)
        email::text email,

        -- Pausing on some issues for the time being (ADR005)
        -- This is text and is not an ID...are we just supposed to create a new Organization for every institution we encounter?
        -- PractitionerRole.organization
        -- We are pausing on institution until we have a better understanding of how to model it correctly
        -- institution::text institution,

        -- PractitionerRole.code...someone's gotta map these to codes
        -- This will require some additional consideration, probably in the IG
        -- investigator_title::text investigator_title,


        --
        access_policy_id::text access_policy_id,
        study_id::text study_id

    from source_data
)

select * from renamed
