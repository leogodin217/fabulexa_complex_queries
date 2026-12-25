# Billing query conventions

The pinned choices every query in this directory implements. The warehouse
README (`../../datasets/saas-billing/README.md`, § Billing spec) states the
stage order and the deliberate ambiguities; this file records which side of
each ambiguity the **reference** takes, so that `scripts/check.sh` against the
reference is an exact-equality test. A candidate query that picks a different
convention is not wrong about billing — it is wrong about *this* spec, and the
diff will say where.

## Output

Three tiers share these conventions; each tier's output is a prefix of the
column list below (`beginner/`: seat and add-on lines; `intermediate/`: plus
usage; `advanced/`: all seven), with `total_due` always the sum of the lines
the tier carries. See `README.md` § Tiers.

One row per **company** (`company_id`, `CMP-#####`) per calendar month
(`billing_month`, the first day of the month, `DATE`), from the month the
company's account was provisioned through the month it cancelled (inclusive), or
the last month of the extract if it never cancelled.

| Column | Meaning |
|---|---|
| `seat_charge` | prorated billable seats × seat price |
| `usage_charge` | rated metered usage after promo, trial, allowance, tiers, negotiated discount |
| `addon_charge` | flat SKU fees the account subscribes to |
| `commit_charge` | committed spend billed up front in the month a term starts |
| `commit_applied` | the part of `usage_charge` covered by the current term's prepaid commit |
| `credit_applied` | credits consumed against this month's invoice |
| `total_due` | `seat_charge + usage_charge + addon_charge + commit_charge − commit_applied − credit_applied` |

All seven are `DECIMAL(12,2)`. The six line columns are each rounded once, at
the very end (half away from zero — DuckDB `ROUND`); `total_due` is the sum of
the six **rounded** lines, so the printed total always equals the printed lines
(and a month its credits cover whole can print −0.01). Every intermediate is
`DECIMAL`, never `DOUBLE`, wide enough that nothing rounds implicitly: inputs
are cast at the boundary (`volume` to `DECIMAL(14,2)`, rates to
`DECIMAL(10,6)`, a unit price to `DECIMAL(14,8)`) and money is carried as
`DECIMAL(28,14)`. The only other rounding is the billable seat fraction,
rounded to 6 decimals. The result therefore does not depend on the order rows
happen to be summed in, or on how a query is restructured.

## Time

- **The month grid is the warehouse calendar.** `dim_date` (one row per day,
  2025-12-01 to 2031-12-31) grouped by `year, month` gives every billing
  month's `month_start`, `next_month_start`, and `days_in_month` (its row
  count). Nothing is generated in the query. The calendar runs past the data
  at both ends (December 2025 and all of 2031 have no billing activity), so
  the grid is not the whole calendar: it is bounded by each account's
  billing span (provisioning month through cancellation month or the end of the
  extract, as above), and no other month appears in the output.
- **An instant belongs to the month of its `*_date_key`** (`dim_account.
  created_date_key`, `fact_usage_event.occurred_date_key`, `fact_credit.
  issued_date_key`, `fact_company_status_history.started_date_key`,
  `dim_company.valid_from_date_key`) looked up on `dim_date.date_key`. The key
  is the local date of the same instant the timestamp column renders, so
  `date_trunc('month', <timestamp>)` agrees with it — a candidate may use
  either. The versioned and windowed dims also carry keys for their bounds
  (`dim_company.valid_from_date_key` / `valid_to_date_key`, likewise on
  `dim_account_terms` and `dim_user_status`;
  `dim_rate_tier.effective_from_date_key` / `effective_to_date_key`;
  `dim_promotion.starts_date_key` / `ends_date_key`; `dim_sku.
  launched_date_key`; `dim_user.created_date_key`). Beyond the five above the
  reference does not use them, but they key to the same day as the column they
  shadow (`valid_to_date_key` is NULL on the current version). Several dims
  share the names `created_date_key`, `valid_from_date_key` and
  `valid_to_date_key`, so qualify them and avoid `USING` / `NATURAL JOIN`
  between those dims.
- **Month end instant** `T` = the last instant of the month. An SCD-2 version
  is "as of month end" when `valid_from < next_month_start AND (valid_to IS
  NULL OR valid_to >= next_month_start)`. The same rule reads `dim_rate_tier`
  windows. For `custom_tier` (DATE, inclusive both ends): `effective_from <=
  month_end_date AND (effective_to IS NULL OR effective_to >= month_end_date)`.
- **The extract ends** in the month of the last `fact_company_status_history`
  transition. It is read from the data, not written into the query.
- **Cancellation month** = the month of the first `dim_company` version
  with `status = 'cancelling'`, reached through `dim_account.company_id`.
  The company cancels in that month and is billed to its end: its seats stay
  `active` on `dim_user_status` and keep their usage. At 00:00 on the 1st of
  the next month its status turns `cancelled` and every seat is offboarded, so
  nothing after the cancellation month is billed. (Read the month off the
  `cancelled` version instead and every cancelled company gets one invoice too
  many.)
- **Account → plan terms** through `dim_account.plan = dim_plan_terms.plan`.

## Stages

1. **Billable seats** — for every `dim_user_status` interval in state `active`
   overlapping the month (`[valid_from, valid_to)`, `valid_to` NULL =
   open), sum the overlapping days; divide by the days in the month. The two
   bounds are times and a seat-day is a calendar day: count from the day of
   `valid_from` up to, but not including, the day of `valid_to`, whatever the
   hour (`date_diff('day', …)`, never `valid_to − valid_from`). Fractional
   seats are kept at 6 decimals. Zero seats is a valid month: the account still
   owes add-ons and commits.
2. **Seat charge** — billable seats × `seat_price` as of month end.
3. **Usage** — `json_extract` the `volume` leaf of `fact_usage_event.context`;
   only `dim_sku.billing_model = 'metered'` sessions count; sum per account, SKU,
   month of `occurred_at`.
4. **Promotion / trial** — a session is dropped before aggregation when a
   `dim_promotion` row of `promotion_type = 'free_usage'` for its SKU has
   `starts_at <= occurred_at < ends_at`, or when `occurred_at <
   dim_account.created_at + trial_days`.
5. **Allowance** — applies to the SKU named `Core` only. Allowance units =
   billable seats × (`included_units_per_seat_override` as of month end, else
   the plan's `included_units_per_seat`). Net volume = `GREATEST(0, volume −
   allowance)`.
6. **Tiered rating** — the ladder for (account, SKU, month) is `custom_tier`
   when any row of it is effective at month end, else `dim_rate_tier` rows
   effective at month end, else no ladder. Units in a band = `GREATEST(0,
   LEAST(net_volume, to_units) − units_below)`, with a NULL `to_units` read as
   unbounded — bands are continuous with an inclusive top. `units_below` is the
   volume under the band, and the two tables write it differently: a
   `dim_rate_tier` band covers the volume above its `from_units`, so it is
   `from_units`; a `custom_tier` band starts at its `from_units`, so it is
   `GREATEST(from_units − 1, 0)`. Volume no band covers (CMP-00311's Analytics
   gap) is unrated. A SKU with no ladder rates all net volume at
   `dim_sku.standard_rate`.
7. **Negotiated discount** — every rated amount is multiplied by
   `pct_of_list_rate / 100` as of month end, **except** a `custom_tier` band in
   `pct_of_list` form, which is `units × standard_rate × pct_of_list / 100` and
   nothing else.
8. **Add-ons** — `flat_fee` of the SKU named `SSO` when `has_sso_addon =
   'yes'`, plus `flat_fee` of `Premium Support` when `has_premium_support_addon
   = 'yes'`, every billed month, never prorated, never drawn from a commit.
9. **Commit** — a term starts at each `dim_account_terms` version whose
   `committed_spend_usd` is positive and differs from the previous version's;
   it ends where the next term starts, or is open. `commit_charge` in a month =
   the sum of commits of terms starting in that month. The month's term is the
   one containing month end; `commit_applied = LEAST(usage_charge, GREATEST(0,
   committed_spend_usd − usage already applied in earlier months of the same
   term))`. Unused commit expires with the term; a term that starts and ends
   inside one month is billed and never drawn.
10. **Credits** — a credit belongs to the account of the company it names.
    It is open from its issue month through the month containing `issued_at +
    credit_validity_days` (the plan's), inclusive. Each month, open credits
    apply in order of `issued_at` then `credit_id` against `pre_credit_total =
    seat + usage + addon + commit_charge − commit_applied`; a credit consumes
    `LEAST(remaining, pre_credit_total − consumed by earlier credits this
    month)`, its remainder carries to the next month, and whatever is left when
    it expires is forfeited. A credit issued after the account's cancellation month is
    never applied.
