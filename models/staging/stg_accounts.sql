-- Staging: clean, rename and cast only. One row per account.

with source as (

    select * from {{ source('clouddesk_raw', 'accounts') }}

),

renamed as (

    select
        cast(account_id as integer)       as account_id,
        trim(company_name)                as company_name,
        nullif(trim(industry), '')        as industry,
        upper(trim(region))               as region,
        cast(signup_date as date)         as signup_date,
        cast(updated_at as timestamp)     as updated_at
    from source

)

select * from renamed
