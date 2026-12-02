-- Adds the fields the ticket fact needs: open flag, priority order,
-- opened date/month, and resolution time (closed_at - opened_at).

with tickets as (

    select * from {{ ref('stg_tickets') }}

)

select
    ticket_id,
    account_id,
    opened_at,
    closed_at,
    cast(opened_at as date)                                      as opened_date,
    cast({{ dbt.date_trunc('month', 'opened_at') }} as date)     as opened_month,
    priority,
    case priority
        when 'urgent' then 1
        when 'high'   then 2
        when 'medium' then 3
        when 'low'    then 4
    end                                                          as priority_rank,
    category,
    status,
    status = 'open'                                              as is_open,
    case
        when status in ('closed', 'resolved')
            then {{ dbt.datediff('opened_at', 'closed_at', 'hour') }}
    end                                                          as resolution_hours
from tickets
