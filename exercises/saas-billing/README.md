# Billing query exercises

The inherited-complex-query teaching track over the `saas-billing` warehouse
(`datasets/saas-billing/warehouse.duckdb` — fetch it with
`datasets/saas-billing/setup.sh`). Every query here is a bare `SELECT` that
runs against that file, and every candidate is graded by `scripts/check.sh`
against the tier's reference: same columns, same rows, exactly.

| Path | What it is |
|---|---|
| `CONVENTIONS.md` | The pinned billing conventions every query implements — read first |
| `<tier>/reference.sql` | The clean form: one CTE per stage, in spec order; its month grid is the warehouse calendar (`dim_date`), bounded by each account's billing span and reached through the `*_date_key` columns |
| `<tier>/inherited.sql` | The same bill as it would look after years of maintenance — identical output |
| `NN-*/` | Debug tickets (nhs-style): `ticket.md` + `query.sql` (a tier query with one planted silent bug) + `solution.md` — see [Debug tickets](#debug-tickets) |
| `personas/` | Three colleagues to ask (`manager.md`, `finance.md`, `data-engineer.md`) as LLM system prompts, plus `examples.md`, worked invoices in tables for made-up accounts — see its [README](personas/README.md) |

The warehouse's data dictionary and the billing spec the queries implement are
in `datasets/saas-billing/README.md`.

## Billing rules

Each customer gets one invoice per calendar month, built in this order. The
technical statement of each rule — which column, which as-of instant, which
side of every ambiguity — is in `CONVENTIONS.md`; this is the business view.

1. **Seats.** Every user holding a live seat is billed for the days they held
   it that month, so a seat added on the 20th costs a third of a month.
   Seat-days × the account's negotiated per-seat price, which changes at
   renewal reviews — the price in force at month end is used.
2. **Usage.** Metered products (Core, Analytics, API, Storage, Workflow) are
   billed on volume consumed. Some volume is free before rating: anything used
   during the account's trial period, and anything on a product during a
   promotional window (the spring campaigns).
3. **Allowance.** Each plan includes a monthly quota of Core units per seat;
   enterprise accounts can negotiate a larger one. Only Core volume above
   seats × quota is charged.
4. **Tiered rating.** The remaining volume is priced band by band — the first
   N units at one rate, the next at a lower one, and so on. Each product has a
   published ladder; the four biggest enterprise accounts have privately
   negotiated ladders (`custom_tier`) that replace it. A product with no ladder
   (Workflow) is charged at flat list price.
5. **Negotiated discount.** Enterprise accounts pay a negotiated percentage of
   list on their usage charge. A custom band priced as a percentage of list
   already embeds this and is not discounted twice.
6. **Add-ons.** Flat monthly fees for SSO and Premium Support, if subscribed.
7. **Commitments.** Enterprise accounts commit to a usage spend for each review
   term and pay it up front when the term starts. Each month's usage charge
   draws down that prepaid balance; once it is exhausted, further usage is
   billed as overage. Whatever is unused when the term ends is forfeited.
8. **Credits.** Goodwill, SLA-breach, and billing-error credits issued at
   reviews are applied to invoices oldest-first, any remainder carrying to the
   next month, until they are used up or expire (90 / 180 / 365 days by plan).
   An invoice never goes below zero.

**Total due** = seats + usage + add-ons + commitment billed − commitment drawn
down − credits applied. An account is billed from the month it was provisioned
through the month it cancelled.

## Tiers

Three tiers, each a prefix of the billing stages with its own (narrower) output
table. The reference of each tier is literally the advanced reference cut
short, so a column shared between tiers carries the same value for the same
company-month — a learner can check beginner work against the full invoice.

| Tier | Stages | Output columns | Inherited form |
|---|---|---|---|
| `beginner/` | 1, 2, 8 — prorated seats × price, flat add-ons | `seat_charge`, `addon_charge`, `total_due` | ~30 lines: terse aliases, comma joins, a digits-table month grid, hardcoded fees, one level of nesting |
| `intermediate/` | 1–8 — adds usage from the JSON payload, promo/trial exclusion, allowance, tiered rating with the `custom_tier` override, negotiated discount | + `usage_charge` | ~60 lines: nested four deep, the seat subquery copy-pasted, plan constants inlined, the ladder override as a `COALESCE` of correlated aggregates; no recursion, no running balance |
| `advanced/` | 1–10 — adds commit drawdown and the FIFO credit ledger | + `commit_charge`, `commit_applied`, `credit_applied` | ~100 lines, longest line 1,600+ chars: everything above plus a cross-month running balance and a recursive ledger that is correct only because of an unstated data property |

Every column is `DECIMAL(12,2)`; `total_due` is the sum of the tier's rounded
lines. On a current DuckDB every reference runs in a few seconds and a full
`check` of any tier in under ten.

## Debug tickets

The nhs track's exercise shape, imported: a numbered directory holds a
`ticket.md` (start here), a `query.sql` — one tier's reference with a single
planted **silent** bug (same columns, same rows, wrong values) — and a
`solution.md` (spoilers, openly readable by design). The ticket names the
tier it grades against; as shipped the query is `DIFFERENT`, and a correct
fix restores `EQUAL`. Solution forms follow the nhs rule: a bug ticket ships
`solution.md` — a prose diagnosis — because the correct code is the tier's
reference itself; a change request ships `solution.sql`, the expected query
the grader runs against, with its rationale required in the file's header
comment. Each bug is one of the warehouse README's documented
"Known traps", planted where the data actually bites, and the comment the
bug hides behind states a *plausible* rule — spotting that the code
contradicts the warehouse is the job.

| # | Exercise | Tier graded against | Trap |
|---|---|---|---|
| 01 | `01-debug-the-dedupe` | beginner | A data-quality "fix" dedupes the SCD-2 seat dimension on `(user_id, valid_from_date_key)` — the day, which was never the version's identity — and silently deletes real seat history |

## Run and check

From the repo root, with the [DuckDB CLI](https://duckdb.org/docs/installation/)
(1.3 or newer) on your `PATH`:

```bash
datasets/saas-billing/setup.sh                                          # once: fetch the warehouse
scripts/run.sh   saas-billing exercises/saas-billing/beginner/inherited.sql   # see what it returns
scripts/check.sh saas-billing beginner my_refactor.sql                  # EQUAL, exit 0
```

`check` builds the reference and your candidate as temp tables and compares
them exactly — column names, types and order, then the multiset of rows. It
prints any column differences, up to twenty differing rows, and a final
`EQUAL` or `DIFFERENT` line. A refactor is correct when it is `EQUAL`.
Windows: the same commands with `setup.bat` / `run.bat` / `check.bat`.
