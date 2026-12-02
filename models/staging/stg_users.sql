-- Staging: clean, rename and cast only. One row per user.

with source as (

    select * from {{ source('clouddesk_raw', 'users') }}

),

renamed as (

    select
        cast(user_id as integer)          as user_id,
        cast(account_id as integer)       as account_id,
        lower(trim(email))                as email,
        -- source mixes 'admin' and 'Admin'
        lower(trim(role))                 as role,
        cast(created_at as date)          as created_date,
        cast(last_login as date)          as last_login_date,
        cast(updated_at as timestamp)     as updated_at
    from source

)

select * from renamed
