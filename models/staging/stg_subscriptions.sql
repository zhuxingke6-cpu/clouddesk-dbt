-- Staging: clean, rename and cast only. One row per subscription.

with source as (

    select * from {{ source('clouddesk_raw', 'subscriptions') }}

),

renamed as (

    select
        cast(subscription_id as integer)      as subscription_id,
        cast(account_id as integer)           as account_id,
        trim(plan)                            as plan,
        cast(seats as integer)                as seats,
        -- 99999 is a placeholder in the source (17 of 70 rows), not a price
        nullif(cast(mrr as integer), 99999)   as mrr,
        -- source mixes 'active' and 'Active'
        lower(trim(status))                   as status,
        cast(started_at as date)              as started_date,
        cast(updated_at as timestamp)         as updated_at
    from source

)

select * from renamed
