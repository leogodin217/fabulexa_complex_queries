# BILL-207 — solution

## The bug

DQ-412's "fix" put a dedupe between the warehouse and the seats stage:

```sql
seat_version as (
    select user_id, status, valid_from, valid_to
    from dim_user_status
    qualify row_number() over (
        partition by user_id, valid_from_date_key
        order by valid_to asc nulls last, status
    ) = 1
),
```

and pointed `billable_seats` at `seat_version` instead of
`dim_user_status`. On every `(user_id, valid_from_date_key)` that carries two
versions, it keeps exactly one — and `order by valid_to asc` keeps the one
that closes first. That is always the short version, the one that ends on
the day it began, so the row that gets deleted is always the one that spans
time.

## Why the dedupe is wrong

`dim_user_status` versions are **timestamp-grained**: `valid_from` and
`valid_to` say the time, and `valid_from_date_key` only the day it fell on.
A seat that changes state twice in one day therefore legitimately puts two
versions on the same `(user_id, valid_from_date_key)` — and the warehouse
does this constantly, because provisioning and activation routinely happen
the same day:

| user | status | valid_from | valid_to | valid_from_date_key |
|---|---|---|---|---|
| USR-000002 | provisioned | 2026-02-23 06:31 | 2026-02-23 14:31 | 20260223 |
| USR-000002 | active | 2026-02-23 14:31 | 2027-10-01 00:00 | 20260223 |
| USR-000002 | offboarded | 2027-10-01 00:00 | NULL | 20271001 |

The first row is a **version that begins and ends on one day**: eight hours
between two times that share a date key. It is not a double-write and not noise
— it is real history. It records that the seat *passed through* `provisioned`,
and in what order, on a day too coarse to tell the two states apart. What such
a version carries for a bill is the **transition**, not days: delete it and you
can no longer see that this seat was provisioned before it activated.

So the day was never the version's identity. The identity is
**`(user_id, valid_from)`**, the time — exactly what the warehouse README's
"Known traps" bullet on statuses that change twice in one day says, for this
table and for `dim_company`. The audit imported a day-grain assumption into a
timestamp-grain table; the premise, not the data, was dirty.

And the table needs no "protecting", because half-open interval logic
already handles it:

- **As-of joins still match exactly one row.** At any instant on
  2026-02-23, `valid_from <= t < valid_to` is true for `provisioned` before
  14:31 and for `active` from 14:31 on, never for both. Zero ambiguity,
  no fan-out, nothing to dedupe.
- **Overlap arithmetic gives it zero days.** The seats stage clamps each
  interval to the month and counts calendar days, from the day of
  `valid_from` up to but not including the day of `valid_to`; a version that
  ends on the day it began counts none and contributes nothing.

That immunity is also why the damage was silent: every *correct* reader of
the table is indifferent to two versions on one day. The only query the dedupe
could ever change is the dedupe's own — by deleting the other row.

Here the dedupe deleted 3,763 rows, every one of them an `active` version
(1,430 closed, 2,333 still open at the end of the extract — those seats lost
their entire billable tail). USR-000002 above keeps only its `provisioned`
row and its `offboarded` row: 585 days of a live seat, gone. Summed over
the five years: $4.56M of $12.46M in seat charges (37%), 6,984 of 9,193
company-months, 414 of 533 companies, every error downward — seat-days can
only be removed by this bug, never added.

## The fix

Delete the `seat_version` CTE and point the seats stage back at the
dimension:

```sql
    join dim_user_status as seat
        on seat.user_id = dim_user.user_id
        and seat.status = 'active'
        and seat.valid_from < billing_month.next_month_start
        and (seat.valid_to is null or seat.valid_to > billing_month.month_start)
```

The fixed file is the beginner reference again. The half-open overlap
predicate *is* the handling of same-day versions; there is nothing to add.

And close DQ-412 by fixing the audit, not the table: the uniqueness test
belongs on `(user_id, valid_from)`, where the warehouse really is unique.

## The traps inside the trap

Two follow-ups the ticket's question 2 is really probing:

- **The "careful" dedupe is still wrong.** Flipping the order to
  `valid_to desc nulls first` keeps the long version and would leave this
  bill byte-identical — and it still destroys history. The short
  rows carry the transitions: any consumer that counts state *entries*
  (onboarding funnels, time-to-activation, an "ever provisioned" flag)
  breaks, and the bill's indifference is a coincidence of what this one
  query reads. "Which version is in force at instant t?" is a question
  for the as-of join, answered per query; it is not a repair to perform
  on the table.
- **`dim_company` is the same trap, and here it bites too.** It carries 218
  such days of its own. On 217 of them it is a short `onboarding` version and
  an `active` one (first on 2026-01-04), and those are invisible to this query
  — the cancellation lookup reads only `status = 'cancelling'` versions. But
  `CMP-00287` onboards, activates and cancels on one day, 2028-10-31. Dedupe
  `dim_company` the same way and the `onboarding` row survives while the
  `cancelling` row is deleted: that company loses its cancellation and gains an
  invoice row for every month to the extract's end, 26 of them (zero charges
  here, since it never had a live seat — but rows the bill should not have).
  The audit would have called the fix safe on every company but one. Unchanged
  output on the rows you looked at is evidence of nothing.

## Verify

```bash
scripts/check.sh saas-billing beginner exercises/saas-billing/01-debug-the-dedupe/query.sql
```

6,984 rows missing and 6,984 extra before the fix; `EQUAL` after.
