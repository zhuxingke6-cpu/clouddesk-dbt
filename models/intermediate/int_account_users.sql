-- Reshapes users (one row per user) to one row per account.

with users as (

    select * from {{ ref('stg_users') }}

)

select
    account_id,
    count(*)                                                    as user_count,
    sum(case when role = 'admin' then 1 else 0 end)             as admin_count,
    sum(case when last_login_date is null then 1 else 0 end)    as never_logged_in_count,
    max(last_login_date)                                        as last_login_date
from users
group by account_id
