-- Reshapes subscriptions (one row per subscription) to one row per account.
-- 24 accounts hold more than one subscription, so joining subscriptions
-- straight onto accounts would duplicate those accounts.

with subscriptions as (

    select * from {{ ref('stg_subscriptions') }}

),

flagged as (

    select
        *,
        status = 'active' as is_active,
        case plan
            when 'Starter'    then 1
            when 'Team'       then 2
            when 'Business'   then 3
            when 'Enterprise' then 4
        end as plan_rank
    from subscriptions

),

per_account as (

    select
        account_id,
        count(*)                                                     as subscription_count,
        sum(case when is_active then 1 else 0 end)                   as active_subscription_count,
        -- placeholder MRR is null, so this sums known MRR only
        sum(case when is_active then mrr else 0 end)                 as active_mrr,
        sum(case when is_active and mrr is null then 1 else 0 end)   as active_subscriptions_missing_mrr,
        sum(case when is_active then seats else 0 end)               as active_seats,
        max(case when is_active then plan_rank end)                  as top_active_plan_rank,
        min(started_date)                                            as first_subscription_date
    from flagged
    group by account_id

)

select
    account_id,
    subscription_count,
    active_subscription_count,
    active_mrr,
    active_subscriptions_missing_mrr,
    active_seats,
    case top_active_plan_rank
        when 1 then 'Starter'
        when 2 then 'Team'
        when 3 then 'Business'
        when 4 then 'Enterprise'
    end as top_active_plan,
    first_subscription_date
from per_account
