# B2B software vendor: billing warehouse

Covers 2026-01-01 00:00:00 to 2030-12-31 23:59:59 (UTC). 16 tables, listed under [Tables](#tables).

## Overview

The billing scenario for the inherited-complex-query teaching track: five
years (2026–2030) of a B2B SaaS vendor. The warehouse carries every billing
**input** this data holds — plan terms, the per-SKU rate ladder,
negotiated commercial terms per account, promotions, credits, seats and
usage — and none of the **outcomes**: there is no invoice table, no commit
balance, no applied-credit residue. Those are the reference query's job, and
the spec below is what that query implements.

The exercises themselves — a clean reference query and an inherited one per
tier, the pinned conventions, and a grader that needs only the DuckDB CLI —
live in [fabulexa_complex_queries](https://github.com/leogodin217/fabulexa_complex_queries),
which also has a ready-made billing warehouse as a DuckDB file, so the track
can be run without forge.

At a glance: 533 companies (83 enterprise, 189 professional, 261 starter;
284 cancel during the run, 274 of them cancelled by its end), 10,281
seats, 432,720 usage sessions, 370
credits, 7 SKUs, 10 rate bands, 5 spring promotions. The company is the
account: `dim_account`, `dim_account_terms` and `fact_account_engagement`
key it by `account_id`, `dim_company` and `fact_credit` by `company_id`, and
both carry the same `CMP-` id.

### Billing spec — the reference query's stage order

One invoice per account per calendar month. Stages run in this order; each
consumes the previous stage's output.

1. **Billable seats** — seats whose `dim_user_status` interval overlaps the
   month in the `active` state, prorated by seat-days over the month's days.
   A seat-day is a calendar day: count from the day of `valid_from` up to, but
   not including, the day of `valid_to`, whatever the time of day. With
   `month_start` and `next_month_start` the first days of the month and of the
   one after, the seat-days are `date_diff('day', greatest(valid_from,
   month_start), least(coalesce(valid_to, next_month_start),
   next_month_start))`. Do not subtract the columns: they are times, and
   `valid_to - valid_from` gives days and hours. A seat active from 15:18 on
   one day to 00:00 two days later has 2 seat-days, and the subtraction holds
   1 whole day.
   `provisioned` and `offboarded` days are not billed. A seat inside a usage
   session stays `active` in this table (that is `using` on
   `fact_user_status_history`), and so does every active seat of a `cancelling`
   company until 00:00 on the 1st, when the company is cancelled and every
   seat is `offboarded` at that instant.
2. **Seat charge** — billable seats × `dim_account_terms.seat_price` as of
   month end.
3. **Usage per account / SKU / month** — the `volume` leaf of
   `fact_usage_event.context` (a JSON payload: `json_extract(context,
   '$.volume')`) summed by the SKU each session bound; only
   `billing_model = metered` SKUs rate.
4. **Promotions** — volume on a SKU during an active `dim_promotion` window
   (`starts_at` ≤ `occurred_at` < `ends_at`) is removed before anything
   else, as is all volume inside the account's free trial (`dim_account.
   created_at` + `dim_plan_terms.trial_days`).
5. **Allowance** — Core (`SKU-001`) volume is netted by billable seats ×
   included units: `dim_account_terms.included_units_per_seat_override` when present,
   else `dim_plan_terms.included_units_per_seat` for the account's plan.
6. **Tiered rating** — the remaining cumulative period volume is walked up
   the ladder band by band. The ladder is `custom_tier` for the account +
   SKU when a row is effective for the month (see that table's notes),
   otherwise `dim_rate_tier` restricted to rows effective at month end. A
   metered SKU with no ladder at all (`Workflow`, `SKU-007`) rates at
   `dim_sku.standard_rate` flat.
7. **Negotiated discount** — the rated amount × `dim_account_terms.
   pct_of_list_rate / 100` as of month end. A `custom_tier` row that
   carries `pct_of_list` instead of `rate` *replaces* this stage for that
   band: it is applied to `dim_sku.standard_rate`, and the account's own
   `pct_of_list_rate` is not applied on top.
8. **Flat add-ons** — `dim_sku.flat_fee` for each `flat` SKU the account
   subscribes to (`dim_account.has_sso_addon` → SSO, `SKU-005`;
   `has_premium_support_addon` → Premium Support, `SKU-006`).
9. **Commit drawdown** — for an enterprise account with `committed_spend_usd` > 0,
   usage charges draw the commit down across the term's months (a term is
   the interval between consecutive `dim_account_terms` versions whose
   `committed_spend_usd` changed); charges above the commit bill as overage; the
   unused balance expires at term end.
10. **Credits** — open `fact_credit` rows (issued before month end, not yet
    expired: `issued_at` + `dim_plan_terms.credit_validity_days`) apply
    FIFO by `issued_at`; a partially consumed credit carries its remainder
    forward. Credits reduce the invoice, never below zero.

**Conventions.** Month-end attribute values (stage 2, 5, 7) are the
`dim_account_terms` version whose `[valid_from, valid_to)` contains the
last instant of the month. The month an instant belongs to is read through
its `*_date_key` on `dim_date` (the local date in the export's zone, UTC),
and a month's length is the calendar's row count for that month. Volume is
in the SKU's own units. A `dim_rate_tier` band covers volume above its
`from_units` up to and including its `to_units` (the first band starts at 0
and includes it), so each band's `from_units` is the `to_units` of the band
below and a volume of exactly 5,000 belongs to the lower band. `custom_tier`
writes its bounds the other way, inclusive on both ends (`from_units` is one
more than the band below's `to_units`): for whole-number volumes the two
say the same thing, but a `BETWEEN from_units AND to_units` join or a
`from_units - 1` unit count is right on one table and wrong on the other.
No session's volume is a whole number here, so a total could fall between two
`custom_tier` bands, where a `BETWEEN` join finds none; no company's summed
volume for a month does.

### Deliberate ambiguities

The spec above picks one reading. The alternatives are real, and a reviewer
of the inherited query should be able to say which one it implements.

- **Price as of when?** — month end (above) vs the instant of each usage
  event. They differ whenever terms change mid-month.
- **Band bounds and the repriced Analytics band** — `dim_rate_tier` has two
  rows for Analytics band 2: `RT-005` (0.20) retired at 2028-07-01 00:00 and
  `RT-010` (0.22) starting at that same instant. "Effective at month end"
  and "effective at event time" can give different bills when a price
  changes inside a month. Here they give the same one: this price changed at
  00:00 on the 1st, so a session's own instant and the end of its month find
  the same row. A query still has to say which reading it takes.
- **Allowance before or after promotion** — the spec removes promo volume
  first; netting the allowance first is the common mistake, because it
  spends allowance on volume that is free anyway. The order matters when both
  apply to one SKU, and here they never do: all 5 promotions are on Analytics
  and the allowance nets only Core. The free trial, whose volume the same
  stage removes, does reach Core: 131 companies use it during their trial, and
  netting the allowance first overbills some of them.
- **Commit terms** — read off `committed_spend_usd` version boundaries (398 changes
  after the 533 opening values) or off the review cadence itself
  (`fact_company_status_history` rows in state `reviewed`, 2,691 of them); the
  two disagree whenever a review leaves the commit unchanged. Here that
  happens only to companies without a commit (every starter and professional
  company); each review of an enterprise company changes its commit, so for
  the companies that have one both readings give the same terms.

### Known traps

- The metered quantity is not a column. It lives inside the JSON
  `fact_usage_event.context` as `volume`; summing anything else sums
  nothing.
- Renewal reviews never touch `dim_company.status` (onboarding / active /
  cancelling / cancelled only). The review timeline — and each credit's issuing review —
  is on `fact_company_status_history`, states `reviewed` and `credit_issued`.
  That table is the account lifecycle only; the seat lifecycle is
  `fact_user_status_history`.
- Counting `dim_account_terms` versions does not count commit terms: of its
  3,094 versions, 931 open a new `committed_spend_usd` (the 533 opening values
  included); the other 2,163 change only the seat price. Seat price moves
  on every plan, the other three only on enterprise companies.
- There is no cancellation column on the account or its terms. A
  cancellation is two `dim_company` versions, one hop away through
  `dim_account.company_id`: `status` = `cancelling` from the moment the company
  cancels, then `cancelled` from 00:00 on the 1st of the next month. The
  `cancelled` version's `valid_from` is the moment billing stops; a query that
  looks only for `cancelled` misses the 10 companies still `cancelling` at
  the end of the data.
- Cancelling does not stop billing. Through the rest of that month the
  company's seats stay `active` on `dim_user_status`, keep their usage, and
  can still be added; at the instant the company is cancelled every seat
  closes into `offboarded` (3,805 seats). Seats and usage both end with the
  last paid month: no seat is billed after its company's `cancelled`
  version starts, and none winds down after it.
- `dim_account.account_id` and `dim_account.company_id` are the same
  `CMP-` id under two names, and `dim_user.account_id`,
  `dim_account_terms.account_id` and `fact_credit.company_id` all carry it.
  `dim_account` is one row per company; `dim_company` and
  `dim_account_terms` are version histories of the same company. Join an
  account to its status or terms as of a date, never on the id alone, or
  every version fans out.
- A seat's billing start is its status history (`dim_user_status`), not its
  place among its company's seats.
- `Workflow` (`SKU-007`) launched mid-run (2028-06-01) and has no
  `dim_rate_tier` rows. An inner join to the ladder silently drops every
  Workflow session (18,964 of them).
- The Analytics band-2 repricing is a **new row** in `dim_rate_tier` with
  its own `effective_from`, not a change to the old one — filter by
  effective window or you will double-count the band.
- `custom_tier.account_id` is written in the same identity surface the
  warehouse elects for companies (`CMP-#####`). Nothing checks this: a
  ladder row for an id that does not exist joins to zero rows and is never
  reported.
- `dim_date` spans 2025-12-01 to 2031-12-31: the five run years (2026–2030),
  the month before the first company signed up (2026-01-04; the
  anchor month of a month-recursive credit ledger), and the year after the
  run, so a credit's expiry or a term end a year out still keys into the
  calendar. A computed date outside that range has no `date_key`; compare
  such dates as dates or instants rather than keying into the calendar. A
  list of months grouped over all of `dim_date` includes December 2025 and
  all of 2031, which have no billing activity; take the list from the months
  that have data when that matters.
  `fact_company_status_history.ended_date_key` is NULL on an interval still open
  at the extract's end, like `ended_at`.
- `dim_account.size_band` is the customer's **headcount** band (employees),
  not its seat count. Seats are read off `dim_user_status`. Across all
  companies seats do follow the band (9.5 per company on average in `1-50`,
  43.9 in `5000+`), because larger customers are more often on the larger
  plans; within one plan the band says next to nothing about seats.
- A status can change twice in one day: 218 times for a company, 3,763 times
  for a seat. A company onboards and activates, or a seat is provisioned and
  activated, on one day. `CMP-00287` onboards, activates and starts cancelling
  on 2028-10-31, and is cancelled on 2028-11-01. `valid_from` and `valid_to` are
  therefore times, and a version's identity is `(id, valid_from)`. Cut to days,
  they put two versions on one date; `valid_from_date_key` does the same. As of
  an instant, a half-open `[valid_from, valid_to)` join matches exactly one row.
  A bare date in that join means its first moment, 00:00, before that day's
  changes. For the status a day ends with, compare days:
  `valid_from::DATE <= day AND (valid_to IS NULL OR valid_to::DATE > day)`.
- `fact_account_engagement` is a health signal, not a billing input: no
  stage reads it. Its rows are intervals of one score; the score on a day is
  the row whose `[score_from, score_to)` contains it. `engagement_score` is
  a `DOUBLE`; expect NULL on each company's first interval, before its first
  daily roll-up.

## How to read these tables

This is a star schema. Fact tables record what happened; dimension tables describe who, what and where. A column marked "joins" holds the key of the table it names: join on the two being equal.

**Fact tables** hold one row per thing that happened, with the keys, times and amounts that belong to it.

**Facts over time** hold one row per stretch of time: a stay, a wait, a status held. Where the table gives an end, it is NULL while the stretch is still open. Where a description says "currently", read it as during that row's own stretch.

**Dimension tables** hold one row per person, place or thing, with its latest values.

**Dimensions with history** hold one row per *version*. When a tracked value changed, the old version ended and a new one began, so one key appears on several rows. Joining on the key alone matches every version and counts each fact more than once. Pick one version:

- the latest values: keep the rows whose end column is NULL (`dim_company.valid_to`). That is the last version in the data, not today's;
- the values at the time of the fact: keep the version that began at or before the fact's time (`dim_company.valid_from`) and had not ended by then.

**The calendar** (`dim_date`) holds one row per day. A column that joins it holds the key of one day.

**Side tables** hold extra rows supplied with the data, such as a price list. Their columns carry no "joins" mark, even where they match another table.

A list of values under a column is everything the column can hold, and a list of joins is everything it can point at. Some may not occur.

## Tables

| Table | Type | Rows |
| --- | --- | --- |
| [`dim_company`](#dim_company) | Dimension with history | 1624 |
| [`dim_account`](#dim_account) | Dimension | 533 |
| [`dim_account_terms`](#dim_account_terms) | Dimension with history | 3094 |
| [`dim_plan_terms`](#dim_plan_terms) | Dimension | 3 |
| [`dim_sku`](#dim_sku) | Dimension | 7 |
| [`dim_rate_tier`](#dim_rate_tier) | Dimension | 10 |
| [`dim_promotion`](#dim_promotion) | Dimension | 5 |
| [`fact_credit`](#fact_credit) | Fact | 370 |
| [`dim_user`](#dim_user) | Dimension | 10281 |
| [`dim_user_status`](#dim_user_status) | Dimension with history | 24351 |
| [`fact_usage_event`](#fact_usage_event) | Fact | 432720 |
| [`fact_company_status_history`](#fact_company_status_history) | Fact over time | 7366 |
| [`fact_user_status_history`](#fact_user_status_history) | Fact over time | 889741 |
| [`fact_account_engagement`](#fact_account_engagement) | Fact over time | 8948 |
| [`dim_date`](#dim_date) | Calendar | 2222 |
| [`custom_tier`](#custom_tier) | Side table | 28 |

### dim_company

One version of one subscribing company's subscription status (onboarding, active, cancelling, cancelled). A company that cancels is cancelling until the end of that month, its seats still billed, and cancelled from 00:00 on the 1st. Renewal reviews never change it.

One row per version, from `valid_from` until `valid_to` (NULL on the latest).

- `company_id` (VARCHAR): The company's id (CMP-#####); join target of dim_account.company_id, fact_credit.company_id and fact_company_status_history.company_id.
- `status` (VARCHAR): The stage the company's account is in. Its history shows when each stage began.
  - `onboarding`: The account is being set up and the subscription is not live yet.
  - `active`: The subscription is live.
  - `cancelling`: The company has cancelled; the subscription runs to the end of the month it cancelled in.
  - `cancelled`: The subscription has ended and every seat is closed.
- `created_at` (TIMESTAMP): Time the company signed up.
- `created_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of the sign-up day.
- `valid_from` (TIMESTAMP): Time this status became current. A company can change status twice in one day.
- `valid_from_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of the day of valid_from.
- `valid_to` (TIMESTAMP): Time this status stopped being current; NULL on the current one.
- `valid_to_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of valid_to; NULL on the current version.

### dim_account

One subscribing company as a commercial account: the plan tier, add-on subscriptions and customer profile picked at sign-up.

- `account_id` (VARCHAR): The company's id (CMP-#####) as the account key; join target of dim_user.account_id, dim_account_terms.account_id, fact_account_engagement.account_id and custom_tier.account_id.
- `company_id` (VARCHAR, joins `dim_company.company_id` (one row per version)): The company itself: the same CMP-##### id as account_id; join to dim_company.company_id and fact_credit.company_id.
- `name` (VARCHAR): Company account's display name.
- `domain` (VARCHAR): Company account's web domain.
- `industry` (VARCHAR): Industry sector of the customer organisation.
- `size_band` (VARCHAR): Headcount band of the customer (employees, not seats).
- `hq_city` (VARCHAR): Headquarters location of the customer organisation.
- `hq_subdivision` (VARCHAR): Headquarters location of the customer organisation.
- `hq_postal_code` (VARCHAR): Headquarters location of the customer organisation.
- `hq_area_code` (VARCHAR): Headquarters location of the customer organisation.
- `billing_street` (VARCHAR): Street line of the account's billing address.
- `billing_phone` (VARCHAR): Billing contact phone number for the account.
- `plan` (VARCHAR): Plan tier (starter, professional, enterprise); joins dim_plan_terms.plan. Values: `starter`, `professional`, `enterprise`.
- `has_sso_addon` (VARCHAR): Whether the company subscribes to the SSO add-on (SKU-005), yes or no. Values: `no`, `yes`.
- `has_premium_support_addon` (VARCHAR): Whether the company subscribes to the Premium Support add-on (SKU-006), yes or no. Values: `no`, `yes`.
- `created_at` (TIMESTAMP): Time the company signed up (the start of its free trial).
- `created_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of the sign-up day.

### dim_account_terms

One version of one company's negotiated terms: seat price, usage discount, committed spend and allowance. A version starts where any of the four changes.

One row per version, from `valid_from` until `valid_to` (NULL on the latest).

- `account_id` (VARCHAR): The company's id (CMP-#####); join to dim_account.account_id.
- `seat_price` (BIGINT): Price the company pays per seat per month. A renewal review can change it, and its history keeps every price.
- `pct_of_list_rate` (BIGINT): Percent of the list rate this company pays for usage; 100 until an enterprise renewal negotiates a discount.
- `committed_spend_usd` (BIGINT): Usage spend committed for the current term (USD); 0 means no commitment. A term starts where this value changes. [USD]
- `included_units_per_seat_override` (BIGINT): Negotiated included Core units per seat per month; NULL until an enterprise review sets it, and overrides dim_plan_terms.included_units_per_seat when present.
- `valid_from` (TIMESTAMP): Time these terms took effect.
- `valid_from_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of the day these terms took effect.
- `valid_to` (TIMESTAMP): Time these terms were superseded; NULL on the current terms.
- `valid_to_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of valid_to; NULL on the current terms.

### dim_plan_terms

The published terms of one plan tier: list seat price, monthly usage allowance per seat, free-trial length and credit validity.

- `plan_terms_id` (VARCHAR): The record's own reference code.
- `plan` (VARCHAR): Plan tier (starter, professional, enterprise); dim_account.plan joins it. Values: `starter`, `professional`, `enterprise`.
- `list_seat_price` (BIGINT): Published monthly price per seat on this plan, before any price agreed with a company. [USD]
- `included_units_per_seat` (BIGINT): Core usage units included per billable seat per month; only usage above seats x this allowance is charged.
- `trial_days` (BIGINT): Number of days after the company signs up in which its usage is not charged. [days]
- `credit_validity_days` (BIGINT): How long a credit can be used after it is issued; after that it expires. [days]

### dim_sku

One product line: how it is billed (metered or flat), its list rate per unit of usage and, when flat, its monthly fee.

- `sku_id` (VARCHAR): The SKU's id (SKU-###); join target of every sku_id column.
- `name` (VARCHAR): Product line's display name.
- `billing_model` (VARCHAR): How the product line is charged.
  - `metered`: Per unit of usage, at the price of each usage band.
  - `flat`: A fixed monthly fee.
- `standard_rate` (DOUBLE): List price per unit of usage volume; the rate a metered SKU with no dim_rate_tier rows is billed at, and the base a custom_tier pct_of_list applies to.
- `flat_fee` (BIGINT): Monthly fee of a flat-fee product line; empty for a metered one. [USD]
- `launched_at` (TIMESTAMP): Time the SKU entered the catalogue.
- `launched_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of the launch day.

### dim_rate_tier

One band of a metered SKU's graduated price ladder: cumulative monthly volume bounds and the per-unit rate inside them. A repriced band is a new row with its own effective window, never an edit of the old one.

- `rate_tier_id` (VARCHAR): The record's own reference code.
- `sku_id` (VARCHAR, joins `dim_sku.sku_id`): The SKU this band prices; join to dim_sku.sku_id.
- `ordinal` (BIGINT): Position of the band among its product line's bands, from 1 upward.
- `from_units` (BIGINT): Usage in the billing period above which this band applies; the first band starts at 0 and includes it. It equals the to_units of the band below.
- `to_units` (BIGINT): Usage in the billing period up to which this band applies, this number included; empty for the top band.
- `rate` (DOUBLE): Price per unit of usage inside this band, before the discount in the company's pct_of_list_rate. [USD]
- `effective_from` (TIMESTAMP): Time this band took effect.
- `effective_from_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of effective_from.
- `effective_to` (TIMESTAMP): Time this band was retired; NULL while it is in force.
- `effective_to_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of effective_to; NULL while in force.

### dim_promotion

One dated campaign that waives rating on one SKU while it runs.

- `promotion_id` (VARCHAR): The record's own reference code.
- `sku_id` (VARCHAR, joins `dim_sku.sku_id`): The SKU whose usage the campaign waives; join to dim_sku.sku_id.
- `name` (VARCHAR): Promotion campaign's display name.
- `promotion_type` (VARCHAR): What the promotion gives; free_usage means usage of the product line is not charged while it runs.
- `starts_at` (TIMESTAMP): Time the campaign started.
- `starts_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of starts_at.
- `ends_at` (TIMESTAMP): Time the campaign ended (exclusive).
- `ends_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of ends_at.

### fact_credit

One credit issued to a company after a renewal review: its face value and reason. How much each invoice consumes is the billing query's job.

- `credit_id` (VARCHAR): The record's own reference code.
- `company_id` (VARCHAR, joins `dim_company.company_id` (one row per version)): The company whose review issued the credit (CMP-#####); join to dim_company.company_id or dim_account.company_id.
- `amount` (BIGINT): Amount of the credit when it was issued. How much of it each invoice uses, and what is left, is worked out from the invoices. [USD]
- `reason` (VARCHAR): Why the credit was given: goodwill, sla_breach or billing_error. Values: `goodwill`, `sla_breach`, `billing_error`.
- `issued_at` (TIMESTAMP): Time the credit was issued.
- `issued_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of issued_at.

### dim_user

One seat holder working inside a subscribing company.

- `user_id` (VARCHAR): The user's id (USR-######); join target of dim_user_status.user_id, fact_usage_event.user_id and fact_user_status_history.user_id.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The company (CMP-#####) this seat belongs to; join to dim_account.account_id.
- `first_name` (VARCHAR): User's given name.
- `last_name` (VARCHAR): User's family name.
- `email` (VARCHAR): User's work email address on their company's domain, following the company's email convention. No two users share an address.
- `job_title` (VARCHAR): User's job title as recorded on the seat.
- `phone` (VARCHAR): User's direct work phone number.
- `created_at` (TIMESTAMP): Time the seat was created.
- `created_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of the seat's creation day.

### dim_user_status

One version of one seat's status (provisioned, active, offboarded); a seat in a usage session stays active, and so does every active seat of a cancelling company until the instant the company is cancelled, when it is offboarded.

One row per version, from `valid_from` until `valid_to` (NULL on the latest).

- `user_id` (VARCHAR): The user's id (USR-######); join to dim_user.user_id.
- `status` (VARCHAR): The stage the user is in. Its history shows when each stage began.
  - `provisioned`: The seat has been created but is not in use yet.
  - `active`: The seat is live.
  - `offboarded`: The seat is closed and the user has left the product. Every seat of a company closes at the instant its subscription ends.
- `valid_from` (TIMESTAMP): Time this status became current. A seat can change status twice in one day.
- `valid_from_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of the day of valid_from.
- `valid_to` (TIMESTAMP): Time this status stopped being current; NULL on the current one.
- `valid_to_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of valid_to; NULL on the current version.

### fact_usage_event

One product usage session: the volume a seat holder ran, attributed to the SKU the session bound.

- `usage_event_id` (BIGINT): The session's id (dense, in creation order).
- `occurred_at` (TIMESTAMP): Time the session was recorded.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of occurred_at.
- `user_id` (VARCHAR, joins `dim_user.user_id`): The seat holder who ran the session; join to dim_user.user_id.
- `sku_id` (VARCHAR, joins `dim_sku.sku_id`): The SKU the session used; join to dim_sku.sku_id.
- `context` (VARCHAR): The session's JSON payload; the metered quantity is its `volume` key (json_extract(context, '$.volume')).

### fact_company_status_history

One interval a company spent in one state of its account: onboarding, active, reviewed (a renewal review), credit_issued, cancelling (to the end of the month it cancels in), cancelled.

- `company_id` (VARCHAR, joins `dim_company.company_id` (one row per version)): The company; join to dim_company.company_id.
- `state` (VARCHAR): The value that took effect.
- `started_at` (TIMESTAMP): Time the company entered the state.
- `ended_at` (TIMESTAMP): Time the company left the state; NULL on an interval still open at the extract's end.
- `started_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of started_at.
- `ended_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of ended_at; NULL like ended_at.

### fact_user_status_history

One interval a seat spent in one state: provisioned, active (idle between sessions), using (inside a session), offboarded (from the instant its company is cancelled).

- `user_id` (VARCHAR, joins `dim_user.user_id`): The seat holder; join to dim_user.user_id.
- `state` (VARCHAR): The value that took effect.
- `started_at` (TIMESTAMP): Time the seat entered the state.
- `ended_at` (TIMESTAMP): Time the seat left the state; NULL on an interval still open at the extract's end.
- `started_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of started_at.
- `ended_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of ended_at; NULL like ended_at.

### fact_account_engagement

One interval during which a company's daily engagement score (1-100, from its count of actively seated users) held one value.

- `account_id` (VARCHAR, joins `dim_account.account_id`): The company; join to dim_account.account_id.
- `engagement_score` (DOUBLE): The published score, a DOUBLE (the property's declared type); NULL on the company's first interval, before the first daily roll-up.
- `score_from` (TIMESTAMP): Time the roll-up published this score.
- `score_to` (TIMESTAMP): Time a different score replaced it; NULL on the company's last score.
- `score_from_date_key` (INTEGER, joins `dim_date.date_key`): dim_date.date_key of score_from.

### dim_date

A calendar, one row per day, keyed by `yyyymmdd`.

One row per day, 2025-12-01 to 2031-12-31.

- `date_key` (INTEGER): `year * 10000 + month * 100 + day` — the `yyyymmdd` smart key; the table's row identity and sort order
- `date` (DATE): The calendar date
- `year` (INTEGER): Calendar year
- `quarter` (INTEGER): 1–4
- `month` (INTEGER): 1–12
- `day` (INTEGER): Day of month, 1–31
- `day_of_week` (INTEGER): ISO weekday, 1 = Monday … 7 = Sunday
- `day_of_year` (INTEGER): 1–366
- `iso_year` (INTEGER): ISO-8601 week-numbering year (differs from `year` around the new year)
- `iso_week` (INTEGER): ISO-8601 week number, 1–53, within `iso_year`
- `month_name` (VARCHAR): English month name (`January` … `December`)
- `day_name` (VARCHAR): English weekday name (`Monday` … `Sunday`)
- `is_weekend` (BOOLEAN): `day_of_week >= 6`

### custom_tier

The side table finance hands over with the words "this is the contract
now" — kept outside the product, and carrying no foreign-key
guarantee.

**Override rule.** For a company + SKU + month, if `custom_tier` has rows
whose `[effective_from, effective_to]` window contains the month end, the
tiered-rating stage uses those rows and ignores `dim_rate_tier` for that
SKU. SKUs the company has no custom rows for fall back to `dim_rate_tier`
as normal. `effective_to` is inclusive; empty means still in force.

**Two pricing forms.** A row carries exactly one of `rate` (a per-unit
price, replaces the band's `dim_rate_tier.rate`) or `pct_of_list` (a
percentage applied to `dim_sku.standard_rate` for volume in that band,
replacing the company's `pct_of_list_rate` — not stacked with it).

**Selection.** The four companies are the enterprise companies with the
largest total usage volume over the run (the summed `volume` of their
seats' sessions): `CMP-00311` (4.56M units), `CMP-00079` (3.06M),
`CMP-00016` (2.41M), `CMP-00077` (2.04M). Their ladders were authored by
hand — the bands and rates are the author's data — with each
`effective_from` on one of that company's real renewal-review dates.

**Irregularities to expect.**

- `CMP-00079` has two Core ladders in sequence — five bands until
  2028-06-17, four bands from 2028-06-18 — with `ordinal` restarting at 1 in
  the second window. Its Analytics and API ladders have a single open
  window; Storage and Workflow have no custom rows.
- `CMP-00016`'s ladder starts mid-life (2029-01-10; the company signed up
  2026-03-27); earlier months rate on `dim_rate_tier`.
- `CMP-00311`'s Analytics ladder has a **coverage gap**: no band covers
  10,001–12,000 units. The spec does not say what happens to volume in the
  gap; the reference query must choose (and document) a rule.
- `CMP-00077`'s Core ladder is in `pct_of_list` form, and the company also
  carries its own negotiated `pct_of_list_rate` on `dim_account_terms`.
- A negotiated rate card lasts to the end of the paid month. `CMP-00077`
  cancels on 2030-04-05 and is `cancelling` until it is cancelled on
  2030-05-01: its April seats and usage are still billed, and its window runs
  to 2030-04-30, so they rate on its own ladder. `CMP-00311`, `CMP-00079` and `CMP-00016` are open at the end
  of the extract.

Negotiated per-company price ladders for the four largest enterprise companies by total usage volume, maintained by account management outside the product. The bands and rates are the author's data, with no reference enforced. Rows override dim_rate_tier for that company and SKU while effective.

- `account_id` (VARCHAR): The company (CMP-#####), written as dim_account.account_id; nothing checks it exists.
- `sku_id` (VARCHAR): The SKU (SKU-###), written as dim_sku.sku_id.
- `ordinal` (BIGINT): Band position within this company's ladder for the SKU, restarting at 1 in each window.
- `from_units` (BIGINT): Inclusive lower bound of cumulative monthly volume, one more than the band below's to_units. Unlike dim_rate_tier.from_units, which the band starts above.
- `to_units` (BIGINT): Inclusive upper bound; empty on the open-ended top band.
- `rate` (DECIMAL(6,4)): Per-unit price for the band; empty when the row carries pct_of_list instead.
- `pct_of_list` (BIGINT): Percent of dim_sku.standard_rate charged in the band, replacing the company's pct_of_list_rate; empty when the row carries rate.
- `effective_from` (DATE): First day the row is in force (one of the company's renewal-review dates).
- `effective_to` (DATE): Last day the row is in force, inclusive; empty while still in force.

This is synthetic data, made with fabulexa-forge, which wrote this file with it. `saas-billing-dimensional-manifest.json` holds the same facts for tools, with the settings that made this dataset.
