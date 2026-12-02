-- Staging: clean, rename and cast only. One row per ticket.

with source as (

    select * from {{ source('clouddesk_raw', 'tickets') }}

),

renamed as (

    select
        cast(ticket_id as integer)        as ticket_id,
        cast(account_id as integer)       as account_id,
        cast(opened_at as timestamp)      as opened_at,
        -- empty while the ticket is open
        cast(closed_at as timestamp)      as closed_at,
        -- source has 5 spellings: Low, Medium, High, high, URGENT
        lower(trim(priority))             as priority,
        trim(category)                    as category,
        -- source mixes 'closed' and 'Closed'
        lower(trim(status))               as status,
        cast(updated_at as timestamp)     as updated_at
    from source

)

select * from renamed
