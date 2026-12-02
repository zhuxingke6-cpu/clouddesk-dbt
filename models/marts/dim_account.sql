-- Account dimension. Grain: one row per account.
-- Both joined models are already one row per account, so the joins cannot
-- multiply rows.

with accounts as (

    select * from {{ ref('stg_accounts') }}

),

subscriptions as (

    select * from {{ ref('int_account_subscriptions') }}

),

users as (

    select * from {{ ref('int_account_users') }}

)

select
    a.account_id,
    a.company_name,
    coalesce(a.industry, 'Unknown')                        as industry,
    a.region,
    a.signup_date,
    coalesce(s.subscription_count, 0)                      as subscription_count,
    coalesce(s.active_subscription_count, 0)               as active_subscription_count,
    coalesce(s.active_subscription_count, 0) > 0           as is_paying_customer,
    s.top_active_plan,
    coalesce(s.active_seats, 0)                            as active_seats,
    coalesce(s.active_mrr, 0)                              as active_mrr,
    coalesce(s.active_subscriptions_missing_mrr, 0)        as active_subscriptions_missing_mrr,
    s.first_subscription_date,
    coalesce(u.user_count, 0)                              as user_count,
    coalesce(u.admin_count, 0)                             as admin_count,
    coalesce(u.never_logged_in_count, 0)                   as never_logged_in_count,
    u.last_login_date
from accounts as a
left join subscriptions as s
    on s.account_id = a.account_id
left join users as u
    on u.account_id = a.account_id
