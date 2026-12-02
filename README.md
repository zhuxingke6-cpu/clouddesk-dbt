# CloudDesk dbt project

ALY 6600 Mini Project 2. Turns CloudDesk's raw SaaS data (accounts, subscriptions, users, support tickets) into tested, query-ready marts on BigQuery.

## Layers

| Layer | Models | Materialized | What it does |
|---|---|---|---|
| Sources | `clouddesk_raw`: accounts, subscriptions, users, tickets | raw tables | Loaded as-is from the 4 CSVs |
| Staging | `stg_accounts`, `stg_subscriptions`, `stg_users`, `stg_tickets` | view | Clean, rename, cast. The only models that call `source()` |
| Intermediate | `int_account_subscriptions`, `int_account_users`, `int_tickets_enriched` | view | Roll subscriptions and users up to one row per account; derive ticket fields such as resolution hours |
| Marts | `fct_tickets`, `dim_account` | table | Thin, query-ready fact and dimension |
| Snapshot | `snap_subscriptions` | snapshot | SCD Type 2 history of subscriptions |

```mermaid
flowchart LR
  A[(accounts)] --> SA[stg_accounts]
  S[(subscriptions)] --> SS[stg_subscriptions]
  U[(users)] --> SU[stg_users]
  T[(tickets)] --> ST[stg_tickets]
  SS --> IAS[int_account_subscriptions]
  SU --> IAU[int_account_users]
  ST --> ITE[int_tickets_enriched]
  SA --> DA[dim_account]
  IAS --> DA
  IAU --> DA
  ITE --> FT[fct_tickets]
  SS --> SN[snap_subscriptions]
```

Naming: `stg_` / `int_` / `fct_` / `dim_` / `snap_` prefixes. Columns ending in `_at` are timestamps, `_date` are dates.

## Setup

- dbt Core 1.12 with the `dbt-bigquery` adapter.
- Raw tables live in the BigQuery dataset `clouddesk_raw` (US), one per CSV: `accounts`, `subscriptions`, `users`, `tickets`.
- Auth is OAuth with the developer's own Google login (`gcloud auth application-default login`). No service account key is used; key creation is disabled by the organization policy, which is the safer default anyway.
- `~/.dbt/profiles.yml` (not in the repo):

```yaml
clouddesk:
  target: dev
  outputs:
    dev:
      type: bigquery
      method: oauth
      project: <gcp-project-id>
      dataset: clouddesk_dbt
      location: US
      threads: 4
```

## How to run

```
dbt run
dbt test
dbt snapshot
```

Or `dbt build`, which runs all three in DAG order. No model reads from the snapshot, so `dbt run` and `dbt test` work on an empty dataset. `dbt snapshot` reads `stg_subscriptions`, so run it after `dbt run`.

On BigQuery, snapshots use a MERGE statement. The BigQuery sandbox blocks DML, so the project needs billing enabled for `dbt snapshot`.

## Snapshot: `snap_subscriptions`

- **What:** subscriptions. Plan, seats, MRR and status change over a subscription's life, and revenue reporting needs the old values.
- **Config:** `strategy: timestamp`, `updated_at: updated_at`, `unique_key: subscription_id`.
- **Why timestamp:** `updated_at` is filled on all 70 rows and is the source system's own change time. `dbt_valid_from` then records when a change happened in the source, not when dbt happened to run.
- **Why not check:** check compares the listed columns on every run and dates each version by run time. It is the fallback when there is no trustworthy `updated_at`, which is not the case here.
- **Why not users:** 24 of 301 users have `updated_at` earlier than `created_at`, so that clock can't be trusted. If user history were needed, I would snapshot users with the check strategy on `role`.
- **Built from staging:** the snapshot reads `stg_subscriptions`, so status casing and the 99999 MRR placeholder are cleaned before history is recorded.
- 8 subscriptions have `updated_at` before `started_at`. I read these as booked ahead of the start date. It does not affect the timestamp strategy.

**Demo of a change.** After a first `dbt snapshot`, simulate an upgrade in the BigQuery console:

```sql
update `<project>.clouddesk_raw.subscriptions`
set plan = 'Business', seats = 25, mrr = 299,
    updated_at = timestamp '2025-07-01 10:00:00'
where subscription_id = 8;
```

Run `dbt snapshot` again. Subscription 8 now has two rows: Team (closed at 2025-07-01 10:00) and Business (current).

## Source issues and how they are handled

| Issue in the raw data | Handling |
|---|---|
| `subscriptions.status` mixes `active` / `Active` | `lower()` in staging; accepted_values test |
| `subscriptions.mrr` = 99999 on 17 of 70 rows | Placeholder set to null in staging. `dim_account.active_subscriptions_missing_mrr` shows where `active_mrr` is understated |
| MRR does not follow plan (Starter at 4999, Enterprise at 49) | MRR taken as given, not derived from plan |
| `users.role` mixes `admin` / `Admin` | `lower()`; accepted_values test |
| `tickets.priority` has 5 spellings: Low, Medium, High, high, URGENT | `lower()` to 4 levels; accepted_values test |
| `tickets.status` mixes `closed` / `Closed` | `lower()`; accepted_values test |
| `tickets.closed_at` empty for the 170 open tickets | Expected. `resolution_hours` is null while open; custom test checks status against closed_at |
| `accounts.industry` empty for 4 accounts | Shown as `Unknown` in `dim_account` |
| `accounts.region` = `NA` for 17 accounts | Means North America; kept as text and tested |
| 24 accounts have several subscriptions, 21 have none | Rolled up to one row per account before the join; accounts with none get 0 |
| Users 1 and 301 share the `user1` prefix | Different domains, so different logins. The email uniqueness test passes |

## Tests

23 tests. They sit where this pipeline can break without an error: the casing cleanup, the snapshot's key and clock, the subscription roll-up into `dim_account`, and the join from the fact to the dimension.

| Test | Where | Why it matters / what breaks if it fails |
|---|---|---|
| unique + not_null | `stg_accounts.account_id` | `dim_account` is one row per account. A repeated id gives a company two rows, so a BI join from `fct_tickets` counts its tickets twice. |
| not_null + accepted_values (NA, EMEA, APAC, LATAM) | `stg_accounts.region` | 17 of 60 accounts are `NA`. A loader that reads `NA` as missing (pandas does by default) would null them, and every region report would lose North America. accepted_values skips nulls, so not_null is needed too. |
| unique + not_null | `stg_subscriptions.subscription_id` | Snapshot `unique_key`. A duplicate makes the next snapshot MERGE fail on BigQuery; a null id never matches its earlier version, so each run would insert it again as a new current row. |
| relationships → `stg_accounts` | `stg_subscriptions.account_id` | `dim_account` left-joins subscriptions onto accounts. A subscription with a missing account is dropped, and its MRR vanishes from every account revenue total. |
| accepted_values (Starter, Team, Business, Enterprise) | `stg_subscriptions.plan` | `top_active_plan` ranks these four. An unknown plan gets no rank, so an account active only on it shows a null top plan. |
| accepted_values (active, churned) | `stg_subscriptions.status` | `status = 'active'` decides what counts as paying. A value the cleanup misses (e.g. `paused`) drops that subscription from `dim_account.active_mrr`. |
| not_null | `stg_subscriptions.updated_at` | The snapshot compares `updated_at`. A null gives that row a null `dbt_valid_from`, and later changes are never detected, so its history stops. |
| unique | `stg_users.email` | Email is the login identity. A second row for one person is counted twice in `dim_account.user_count` and `admin_count`. |
| accepted_values (admin, member, viewer) | `stg_users.role` | The source has `admin` 75 times and `Admin` 74 times. `admin_count` counts `role = 'admin'`, so a missed casing would cut it roughly in half. |
| not_null | `stg_tickets.opened_at` | `resolution_hours` and `opened_month` start from it. A null drops the ticket from monthly volume and from average resolution time. |
| accepted_values (low, medium, high, urgent) | `stg_tickets.priority` | One spelling that escapes the cleanup splits a priority into two groups (123 `High` vs 119 `high`) and gets a null `priority_rank`. |
| accepted_values (open, closed, resolved) | `stg_tickets.status` | `is_open` and `resolution_hours` key off status. An unexpected value is neither open nor resolved, so the ticket has no resolution time. |
| unique + not_null | `fct_tickets.ticket_id` | The fact's grain. A duplicate doubles that ticket in counts and in average resolution time. |
| not_null + relationships → `dim_account` | `fct_tickets.account_id` | BI slices tickets by industry, region or plan through this join. An orphan ticket drops out, so segment totals stop adding up to the overall count. |
| unique + not_null | `dim_account.account_id` | The most fragile join: 24 accounts have several subscriptions. Joining `stg_subscriptions` directly would repeat those accounts and count their users and MRR once per subscription. |
| **custom** `assert_ticket_close_state_is_consistent` | `stg_tickets` | Business rule: open tickets have no `closed_at`; closed or resolved tickets have one, not earlier than `opened_at`. Average resolution time by priority depends on it: a reopened ticket that keeps its old `closed_at` looks resolved, a closed ticket with no `closed_at` drops out, and a negative gap drags the average down. Helpdesk tools often reopen tickets without clearing `closed_at`. It runs on staging, so `dbt build` stops before `fct_tickets` is rebuilt with wrong numbers. |
| **custom** `assert_active_mrr_reconciles` | `stg_subscriptions` vs `dim_account` | Total active MRR must match across the roll-up. A join that duplicates or drops subscriptions changes the mart's revenue total without any other error. |
