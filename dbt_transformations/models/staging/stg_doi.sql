
with source_data as (
    select * from {{ source('cam', 'doi') }}
),

renamed as (
    select

        do_id::text as do_id,
        bibliographic_reference::text as biobliographic_reference,
        access_policy_id::text as access_policy_id

    from source_data
)

select * from renamed
