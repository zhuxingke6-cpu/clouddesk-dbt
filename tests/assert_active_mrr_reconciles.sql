-- Rule: total active MRR must be the same in dim_account as in stg_subscriptions.
--
-- Why: dim_account is where subscriptions are rolled up and joined to
-- accounts. If that join duplicates accounts (24 of them have several
-- subscriptions) or drops subscriptions whose account is missing, the revenue
-- total in the mart drifts from the source and nothing else errors.
--
-- Returns one row with both totals when they differ.

with staging_total as (

    select coalesce(sum(mrr), 0) as total_mrr
    from {{ ref('stg_subscriptions') }}
    where status = 'active'

),

mart_total as (

    select coalesce(sum(active_mrr), 0) as total_mrr
    from {{ ref('dim_account') }}

)

select
    s.total_mrr as staging_active_mrr,
    m.total_mrr as dim_account_active_mrr
from staging_total as s
cross join mart_total as m
where s.total_mrr <> m.total_mrr
