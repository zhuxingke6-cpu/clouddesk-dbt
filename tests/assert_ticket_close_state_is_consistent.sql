-- Business rule: a ticket's status and closed_at must agree.
--   open             -> closed_at is empty
--   closed/resolved  -> closed_at is filled and not earlier than opened_at
--
-- Why: fct_tickets.resolution_hours = closed_at - opened_at, and average
-- resolution time by priority is the main support KPI. If the rule breaks:
--   * a reopened ticket that keeps its old closed_at still looks resolved,
--   * a closed ticket with no closed_at drops out of the average,
--   * closed_at before opened_at gives negative hours and drags it down.
-- Helpdesk tools often reopen tickets without clearing closed_at, so this
-- can fail on real data. It runs on staging so `dbt build` stops before
-- fct_tickets is rebuilt with wrong numbers.
--
-- Returns the rows that break the rule. The test passes when none come back.

select
    ticket_id,
    status,
    opened_at,
    closed_at
from {{ ref('stg_tickets') }}
where (status = 'open' and closed_at is not null)
   or (status in ('closed', 'resolved') and closed_at is null)
   or closed_at < opened_at
