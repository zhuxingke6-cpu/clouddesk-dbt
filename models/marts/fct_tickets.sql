-- Ticket fact. Grain: one row per support ticket.

select
    ticket_id,
    account_id,
    opened_date,
    opened_month,
    opened_at,
    closed_at,
    priority,
    priority_rank,
    category,
    status,
    is_open,
    resolution_hours
from {{ ref('int_tickets_enriched') }}
