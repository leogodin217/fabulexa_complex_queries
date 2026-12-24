# Cascade Coffee Supply: data warehouse

Covers 2025-10-01 00:00 to 2027-01-01 00:00 (America/Los_Angeles). 56 tables, listed under [Tables](#tables).

## Overview

Cascade Coffee Supply sells coffee equipment, parts and cups to about 600
cafés, roasters, bakeries, hotels and offices across Oregon and southwest
Washington. It installs and repairs the machines it sells, helps when something goes
wrong, sends its bills on account, and has a staff of sixty or so. This warehouse holds fifteen months of that, from 2025-10-01 to
the end of 2026: every order, bill, payment, support case, technician's job,
shift and payslip, in one place, about the same customers and the same people.

The business, its people and its customers are invented. The cities are real.

### Start with seven tables

There are 56 tables here, and nobody needs 56 tables on the first day. Seven
of them are a complete, tidy star, and everything a first course in SQL asks
for can be asked of them:

| Table | One row for each |
|---|---|
| `dim_account` | customer |
| `dim_city`, `dim_territory` | city, and the sales territory it is in |
| `dim_product`, `dim_product_category` | thing in the catalog, and the section it is in |
| `dim_order` | order, with its amount |
| `fact_order_line` | product on an order: how many, at what price |

The first line of each query names the file it runs on: `dimensional.yaml` is this warehouse.

A first question, on one table. How many customers are there of each kind?

```sql
-- on the dimensional.yaml export
SELECT account_type, count(*) AS customers
FROM dim_account
GROUP BY account_type
ORDER BY customers DESC;
```

Result:

| account_type | customers |
|---|---:|
| café | 367 |
| bakery-café | 93 |
| hotel-restaurant | 59 |
| roaster | 51 |
| office-campus | 37 |

A second, on three. Every customer is in a city and every city in a
territory:

```sql
-- on the dimensional.yaml export
SELECT t.name AS territory, count(*) AS customers
FROM dim_account a
JOIN dim_city c ON c.city_id = a.city_id
JOIN dim_territory t ON t.territory_id = c.territory_id
GROUP BY t.name
ORDER BY customers DESC;
```

Result:

| territory | customers |
|---|---:|
| Metro | 301 |
| Valley | 149 |
| Central & South | 105 |
| Coast & Gorge | 52 |

And one order as it stands on paper. Amounts are whole
cents, so divide by 100 for dollars:

```sql
-- on the dimensional.yaml export
SELECT l.line_number, p.name AS product, l.quantity,
       l.unit_price_cents / 100 AS price, l.line_amount_cents / 100 AS amount
FROM fact_order_line l
JOIN dim_product p ON p.product_id = l.product_id
WHERE l.order_id = 'SO-222767'
ORDER BY l.line_number;
```

Result:

| line_number | product | quantity | price | amount |
|---:|---|---:|---:|---:|
| 1 | Paper hot cup, 12 oz, case of 1,000 | 2 | 88 | 176 |
| 2 | Four-cup carrier, case of 300 | 3 | 57 | 171 |
| 3 | Sanitizer tablets, 150 count | 1 | 12 | 12 |

When these feel easy, take the next level.

### Five levels

Each level adds tables to the ones before it. A table you know may have a key
to one you have not met: leave that column alone until its level comes.

| Level | What you practice | Tables it adds | Columns to leave for later |
|---|---|---|---|
| 1 First queries | `SELECT`, filters, simple joins, sums | the seven above | in `dim_order` and `dim_account`: the keys to people, quotes and sites |
| 2 The sales floor | joins over many tables, window functions, funnels | `dim_employee`, `dim_contact`, `dim_opportunity`, `dim_quote`, `fact_opportunity_stage` | `equipment_id` in `dim_opportunity`, `conversation_id` in `dim_quote` |
| 3 The sales mart | dimensional modeling, slowly changing dimensions, a calendar | `dim_date`, `dim_product_price`, `dim_account_terms`, `fact_account_owner`, `dim_policy` | |
| 4 Processes | what a plain star does not hold: accumulating snapshots, events, bridges | orders on their way: `fact_order_status`, `fact_credit_hold`, `fact_shipment`, `fact_shipment_status`, `fact_return`. Money: `dim_invoice`, `fact_invoice_line`, `fact_invoice_status`, `dim_payment`, `fact_payment_application`, `fact_credit_note`, `fact_statement`, `fact_reminder`, `fact_account_standing`. Support: `dim_support_case`, `fact_case_event`, `fact_case_status`, `fact_case_assignment`, `dim_conversation` | in `dim_support_case`: the keys to machines, jobs and technicians. Cases about an order have an `order_id`; leave the others |
| 5 The whole company | joins across departments, calendars, capacity | machines and jobs: `dim_equipment`, `fact_equipment_status`, `dim_service_plan`, `dim_work_order`, `fact_work_order_status`, `fact_visit`, `fact_part_used`, `fact_job_assignment`, `dim_truck`, `dim_place`. People: `fact_warehouse_task`, `fact_absence`, `fact_shift_cover`, `fact_overtime`, `fact_payslip`, `fact_vacancy`, `dim_shift_pattern`, `fact_shift`, `fact_roster_assignment`, `fact_finance_run` | |

Questions to try, two for each level. None of the answers is on this page.

1. Which ten products brought in the most money? Which customers never
   placed an order?
2. Of the opportunities that got a quote, how many were won, by representative?
   How long does each stage take?
3. What did each customer's tier say on the day of each order? Who looked
   after a given customer on a given day?
4. How many days pass from an order to its last box, its bill and its last
   payment? How many cases got their first answer within the target that stood
   when they were opened?
5. How many repairs were done in one visit? In which weeks did the technicians
   miss the most shifts, and what did it do to the jobs?

### How the tables are named

- A `dim_` table has one row for a **thing**: a customer, a product, and also
  an order, a bill, a case or a job, as it stands at the end of the data. The
  facts point at it by its key. Many warehouses would call orders, invoices,
  payments and quotes facts; here they are dimensions because a `dim_` table
  has one row a thing, and each of them is one thing whose status changes,
  with its lines, steps and payments in the facts that point at it.
- A `fact_` table has one row for something that **happened** to those things:
  a line, a payment to a bill, a visit, a shift.
- `dim_product_price`, `dim_account_terms` and `dim_policy` keep **versions**: one row for each
  stretch in which nothing changed, `valid_from` to `valid_to`.
- A table ending in `_status` or `_stage` is a **process**: one row for each
  step of each order, case or job, `began_at` to `ended_at`.
- `_cents` is money in whole cents. `_at`, `_from` and `_to` are Portland
  local time, without a zone, so the difference of two of them is an hour off
  when a change of the clock falls between: for 3,676 of the 18,392 bills,
  `dim_invoice.due_at` less `issued_at` is an hour more or less than the
  customer's terms (30 days reads 29 days 23 hours across November's change).
  `_date_key` joins `dim_date.date_key`. A length of time ends in its unit,
  `_days` or `_hours`.

### Reading a process

An order goes through ten steps or more, over weeks or months. Here is one that
went in two boxes, because part of it was out of stock:

```sql
-- on the dimensional.yaml export
SELECT status,
       strftime(began_at, '%Y-%m-%d %H:%M') AS began,
       round(epoch(ended_at - began_at) / 3600, 1) AS hours
FROM fact_order_status
WHERE order_id = 'SO-222767'
ORDER BY began_at;
```

Result:

| status | began | hours |
|---|---|---:|
| added_up | 2026-02-09 07:24 | 0 |
| credit_checked | 2026-02-09 07:25 | 0.4 |
| picking | 2026-02-09 07:49 | 0.4 |
| picked | 2026-02-09 08:14 | 0.1 |
| being_packed | 2026-02-09 08:20 | 0.3 |
| packed | 2026-02-09 08:36 | 0 |
| awaiting_stock | 2026-02-09 08:37 | 195.9 |
| released_to_warehouse | 2026-02-17 12:29 | 0.6 |
| picking | 2026-02-17 13:08 | 0.5 |
| being_packed | 2026-02-17 13:35 | 0.2 |
| packed | 2026-02-17 13:48 | 18.9 |
| out_for_delivery | 2026-02-18 08:41 | 3.2 |
| delivered | 2026-02-18 11:54 | 2.6 |
| invoiced | 2026-02-18 14:28 | 37.8 |
| awaiting_payment | 2026-02-20 04:13 | 486.5 |
| paid | 2026-03-12 10:41 | NULL |

The last status never ends, so its hours are empty. `picking`, `being_packed` and
`packed` come twice: take the first or the last on purpose, never by chance.

A report about orders wants the opposite shape: one row an order and a column
a milestone, some empty until the day comes. That is an accumulating snapshot,
and it is yours to build:

```sql
-- on the dimensional.yaml export
SELECT o.order_id,
       strftime(o.placed_at, '%m-%d') AS placed,
       strftime(min(s.began_at) FILTER (WHERE s.status = 'picking'), '%m-%d') AS first_picked,
       strftime(max(s.began_at) FILTER (WHERE s.status = 'out_for_delivery'), '%m-%d') AS last_box_left,
       strftime(max(s.began_at) FILTER (WHERE s.status = 'delivered'), '%m-%d') AS all_there,
       strftime(max(s.began_at) FILTER (WHERE s.status = 'paid'), '%m-%d') AS paid
FROM dim_order o
JOIN fact_order_status s ON s.order_id = o.order_id
WHERE o.order_id IN ('SO-222766', 'SO-222767', 'SO-222768')
GROUP BY o.order_id, o.placed_at
ORDER BY o.order_id;
```

Result:

| order_id | placed | first_picked | last_box_left | all_there | paid |
|---|---|---|---|---|---|
| SO-222766 | 02-09 | 02-09 | 02-09 | 02-10 | 02-24 |
| SO-222767 | 02-09 | 02-09 | 02-18 | 02-18 | 03-12 |
| SO-222768 | 02-09 | 02-09 | 02-09 | 02-10 | 04-07 |

The funnel, the bills, the cases, the jobs, the machines and the boxes have the same
kind of table, and it reads the same way.

A repair crosses two departments, support and field service. This follows one from
the customer's call to the part that was fitted:

```sql
-- on the dimensional.yaml export
SELECT c.case_id, a.name AS customer, m.name AS machine, v.visit_number AS visit,
       e.name AS technician, v.outcome, p.name AS part
FROM dim_support_case c
JOIN dim_account a ON a.account_id = c.account_id
JOIN dim_equipment q ON q.equipment_id = c.equipment_id
JOIN dim_product m ON m.product_id = q.product_id
JOIN dim_work_order w ON w.case_id = c.case_id
JOIN fact_visit v ON v.work_order_id = w.work_order_id
JOIN dim_employee e ON e.employee_id = v.technician_id
LEFT JOIN fact_part_used u ON u.work_order_id = w.work_order_id AND v.outcome = 'done'
LEFT JOIN dim_product p ON p.product_id = u.product_id
WHERE c.case_id = 'CS-031381'
ORDER BY v.visit_number;
```

Result:

| case_id | customer | machine | visit | technician | outcome | part |
|---|---|---|---:|---|---|---|
| CS-031381 | Basalt & Bean | Dunmere Works two-group | 1 | Carmen Villasenor | part_needed | NULL |
| CS-031381 | Basalt & Bean | Dunmere Works two-group | 2 | Nate Ostrander | done | Group head gasket, 8.5 mm |

### When a value is emptied

Most columns here fill up and stay filled. Two facts of this company end, and the
data says so by emptying the value again. A third is empty from the start, on an
order placed while its customer has no representative:

- **A customer without a representative.** When a representative leaves, their
  customers have nobody until a colleague takes them over, usually some two and a
  half days, over a weekend. Once an account is closed, nobody looks after it any more.
- **An order without a representative.** An order placed in those days names
  nobody in `dim_order.sales_rep_id`, and stays that way.
- **A hold that is over.** `dim_order.hold_reason` says why an order is held, and
  only while it is held.

An empty cell of these is an answer: *nobody*, *not held*. It is not a value
somebody forgot, and functions made to skip gaps give wrong answers here. In
`fact_account_owner` such a period has a row of its own:

```sql
-- on the dimensional.yaml export
SELECT o.account_id, e.name AS representative,
       strftime(o.owned_from, '%Y-%m-%d %H:%M') AS owned_from,
       strftime(o.owned_to, '%Y-%m-%d %H:%M') AS owned_to
FROM fact_account_owner o
LEFT JOIN dim_employee e ON e.employee_id = o.employee_id
WHERE o.account_id = 'C-1559'
ORDER BY o.owned_from;
```

Result:

| account_id | representative | owned_from | owned_to |
|---|---|---|---|
| C-1559 | Marcus Tillery | 2026-07-08 10:10 | 2026-09-11 23:30 |
| C-1559 | NULL | 2026-09-11 23:30 | 2026-09-14 09:59 |
| C-1559 | Heather Stroud | 2026-09-14 09:59 | 2026-11-16 10:42 |
| C-1559 | Piotr Zielonka | 2026-11-16 10:42 | NULL |

Six ways to get it wrong, each with the query that gets it right.

**1. "The latest value" that skips empty ones.** `arg_max`, `max_by` and
`last_value(... IGNORE NULLS)` pass over the empty period and give a representative
to customers who have none. The row whose period holds the instant is right:

```sql
-- on the dimensional.yaml export
WITH skips AS (
    SELECT account_id, arg_max(employee_id, owned_from) AS employee_id
    FROM fact_account_owner
    GROUP BY account_id
), holds AS (
    SELECT account_id, employee_id
    FROM fact_account_owner
    WHERE owned_to IS NULL
)
SELECT 'arg_max' AS query, count(*) FILTER (WHERE employee_id IS NULL) AS without_a_representative FROM skips
UNION ALL
SELECT 'the period that has not ended', count(*) FILTER (WHERE employee_id IS NULL) FROM holds;
```

Result:

| query | without_a_representative |
|---|---:|
| arg_max | 0 |
| the period that has not ended | 10 |

**2. An `ASOF` join, on an older DuckDB.** At noon on Saturday 2026-09-12 nobody
looked after customer C-1559. DuckDB 1.3 answers with the old representative when the table
on the left is small; DuckDB 1.4 is right. A join on both ends of the
period is right on every version and in every database:

```sql
-- on the dimensional.yaml export
WITH asked AS (
    SELECT 'C-1559' AS account_id, TIMESTAMP '2026-09-12 12:00:00' AS asked_at
)
SELECT a.account_id, o.owned_from IS NOT NULL AS period_found, o.employee_id
FROM asked a
LEFT JOIN fact_account_owner o
       ON o.account_id = a.account_id
      AND o.owned_from <= a.asked_at
      AND (a.asked_at < o.owned_to OR o.owned_to IS NULL);
```

Result:

| account_id | period_found | employee_id |
|---|---|---|
| C-1559 | true | NULL |

**3. Dropping the empty rows before a window function.** Without them, `LEAD`
runs each representative's time on to the next one's start, through the days
nobody was there. Let the window see every row, or use `owned_to`, and filter
afterwards:

```sql
-- on the dimensional.yaml export
WITH dropped AS (
    SELECT account_id, owned_from,
           lead(owned_from) OVER (PARTITION BY account_id ORDER BY owned_from) AS next_from
    FROM fact_account_owner
    WHERE employee_id IS NOT NULL
)
SELECT count(*) AS periods_too_long,
       round(sum(epoch(d.next_from - o.owned_to)) / 86400) AS days_too_many
FROM dropped d
JOIN fact_account_owner o USING (account_id, owned_from)
WHERE d.next_from > o.owned_to;
```

Result:

| periods_too_long | days_too_many |
|---:|---:|
| 134 | 392 |

**4. Going through the customer for the representative of an order.**
`dim_account.sales_rep_id` is who looks after the customer now. For a closed account that is
nobody, and its orders of last year lose theirs too. The order has its own:

```sql
-- on the dimensional.yaml export
SELECT count(*) FILTER (WHERE a.sales_rep_id IS NULL) AS nobody_by_the_customer,
       count(*) FILTER (WHERE o.sales_rep_id IS NULL) AS nobody_by_the_order,
       count(*) FILTER (WHERE a.sales_rep_id <> o.sales_rep_id) AS somebody_else
FROM dim_order o
JOIN dim_account a ON a.account_id = o.account_id;
```

Result:

| nobody_by_the_customer | nobody_by_the_order | somebody_else |
|---:|---:|---:|
| 227 | 20 | 2,586 |

**5. An inner join to the representative.** It drops the orders without
one, and the lines of the report no longer add up to its total. Keep a line for
them:

```sql
-- on the dimensional.yaml export
SELECT coalesce(e.name, 'nobody') AS representative, count(*) AS orders
FROM dim_order o
LEFT JOIN dim_employee e ON e.employee_id = o.sales_rep_id
GROUP BY ALL
ORDER BY orders
LIMIT 3;
```

Result:

| representative | orders |
|---|---:|
| Tobias Renner | 4 |
| nobody | 20 |
| Luis Carranza | 82 |

**6. Asking today's column about the past.** `dim_order.hold_reason` is filled on
the orders held now. Every hold there ever was is in `fact_credit_hold`:

```sql
-- on the dimensional.yaml export
SELECT (SELECT count(*) FROM dim_order WHERE hold_reason IS NOT NULL) AS held_now,
       (SELECT count(*) FROM fact_credit_hold) AS holds,
       (SELECT count(*) FROM fact_credit_hold WHERE held_to IS NOT NULL) AS over_again;
```

Result:

| held_now | holds | over_again |
|---:|---:|---:|
| 5 | 345 | 340 |

If you were given a copy of this data with mistakes planted in it, an empty
cell may be either: an answer, or a value somebody lost. The period tables tell
most of them apart, and the list of planted mistakes the rest.

### Other traps

- **A step that took no time has no row.** An order that finds a picker free is
  never seen waiting for one. The average of the waits that have a row is the
  average of those who waited; count the others as zero:

  ```sql
  -- on the dimensional.yaml export
  WITH waits AS (
      SELECT order_id, sum(epoch(ended_at - began_at)) / 3600 AS hours
      FROM fact_order_status
      WHERE status = 'released_to_warehouse' AND ended_at IS NOT NULL
      GROUP BY order_id
  ), picked AS (
      SELECT DISTINCT order_id FROM fact_order_status WHERE status = 'picking'
  )
  SELECT count(*) AS picked_orders, count(w.hours) AS with_a_wait,
         round(avg(w.hours), 1) AS average_of_the_waits,
         round(avg(coalesce(w.hours, 0)), 1) AS average_of_the_orders
  FROM picked p LEFT JOIN waits w USING (order_id);
  ```

  Result:

  | picked_orders | with_a_wait | average_of_the_waits | average_of_the_orders |
  |---:|---:|---:|---:|
  | 18,162 | 10,912 | 5.7 | 3.4 |
- **Three processes in one table.** `fact_invoice_status` follows every bill
  three times: the money (`collection`), its age (`aging`) and the reminders
  (`dunning`). Without `WHERE process = ...` every bill counts three times:

  ```sql
  -- on the dimensional.yaml export
  SELECT process, count(*) AS status_rows, count(DISTINCT invoice_id) AS bills
  FROM fact_invoice_status
  GROUP BY process
  ORDER BY process;
  ```

  Result:

  | process | status_rows | bills |
  |---|---:|---:|
  | aging | 42,394 | 18,392 |
  | collection | 90,553 | 18,392 |
  | dunning | 61,458 | 18,392 |
- **A step can come more than once.** A customer who wants something else gets a
  new quote, so the funnel counts opportunities, not rows:

  ```sql
  -- on the dimensional.yaml export
  SELECT count(*) AS quotes_sent, count(DISTINCT opportunity_id) AS opportunities
  FROM fact_opportunity_stage
  WHERE status = 'quote_sent';
  ```

  Result:

  | quotes_sent | opportunities |
  |---:|---:|
  | 1,238 | 1,008 |
- **A key to a version table finds every version.** Joined on `account_id`
  alone, `dim_account_terms` repeats the orders of each customer whose tier or limit
  changed. Take the version of the day:

  ```sql
  -- on the dimensional.yaml export
  SELECT count(*) AS orders,
         (SELECT count(*) FROM dim_order JOIN dim_account_terms USING (account_id)) AS on_the_key_alone,
         count(t.tier) AS with_the_version_of_the_day
  FROM dim_order o
  LEFT JOIN dim_account_terms t
         ON t.account_id = o.account_id
        AND t.valid_from <= o.placed_at
        AND (o.placed_at < t.valid_to OR t.valid_to IS NULL);
  ```

  Result:

  | orders | on_the_key_alone | with_the_version_of_the_day |
  |---:|---:|---:|
  | 18,243 | 20,310 | 18,243 |

  The same goes for `dim_policy`: judge a case or a bill by the policy that stood
  that day, not by the one that stands now. A target in it is a length of time and
  no more: whether nights and weekends count is not written down, so decide, and
  say which you took.
- **Payments and bills are many to many.** One payment covers several bills
  and one bill may take two payments. `dim_payment.amount_cents` is the whole
  payment, so joined to its bills it counts once for each of them. Behind that
  join, add up `fact_payment_application.amount_applied_cents`:

  ```sql
  -- on the dimensional.yaml export
  SELECT (SELECT sum(amount_cents) FROM dim_payment) / 100 AS paid,
         sum(p.amount_cents) / 100 AS counted_again,
         sum(x.amount_applied_cents) / 100 AS applied
  FROM fact_payment_application x
  JOIN dim_payment p ON p.payment_id = x.payment_id;
  ```

  Result:

  | paid | counted_again | applied |
  |---:|---:|---:|
  | 9,618,597.5 | 19,532,260.5 | 9,618,597.5 |

  The same happens with `dim_order.amount_cents` behind a join to
  `fact_order_line`: there, add up `line_amount_cents`.
- **What was ordered is not what was billed.** An order that was called off has lines
  and an amount, and no bill; one still in the warehouse has none yet:

  ```sql
  -- on the dimensional.yaml export
  SELECT o.status, count(*) AS orders, sum(o.amount_cents) / 100 AS goods
  FROM dim_order o
  WHERE NOT EXISTS (SELECT 1 FROM dim_invoice i WHERE i.order_id = o.order_id)
  GROUP BY o.status
  ORDER BY orders DESC;
  ```

  Result:

  | status | orders | goods |
  |---|---:|---:|
  | cancelled_before_pick | 73 | 38,217 |
  | awaiting_stock | 24 | 14,408.5 |
  | packed | 8 | 3,977 |
  | on_credit_hold | 5 | 3,998.5 |
  | released_to_warehouse | 3 | 1,458 |
- **Bills from before the data begins** were carried over as one sum. They have an
  amount, but no order and no lines, and an inner join to either loses them:

  ```sql
  -- on the dimensional.yaml export
  SELECT order_id IS NULL AS carried_over, count(*) AS bills, sum(amount_cents) / 100 AS amount
  FROM dim_invoice
  GROUP BY 1
  ORDER BY 1;
  ```

  Result:

  | carried_over | bills | amount |
  |---|---:|---:|
  | false | 18,130 | 11,178,725 |
  | true | 262 | 144,786.5 |
- **An amount here is the settled one.** A customer whose order is too small for
  free delivery may add something to it: one order in eight grows this way in its
  first hour, before anything is picked. These tables have what each order came
  to. The systems this warehouse is filled from recorded the steps as well.
- **One table, two meanings.** `dim_product` has two keys to
  `dim_product_category`, `dim_support_case` three to `dim_employee`, and `dim_employee` and `dim_place` point at
  themselves. Join once for each, under its own alias.
- **The data ends in the middle of things.** On the last day orders are on
  the road, bills are open and cases wait. An empty `ended_at` or `valid_to`
  means "still so on 2026-12-31", and a rate over the last weeks counts
  things that had no time to finish.
- **Clocks change.** Times are Portland's, and the clock goes back an hour on
  2025-11-02 and 2026-11-01 and forward on 2026-03-08. A stretch across one of those
  nights comes out an hour short or long.
- **One visit is not always a finished job.** A job with a single row in
  `fact_visit` may have ended with the machine beyond repair, or may still wait for a
  part. `fact_visit.outcome` says which.
- **A seat says which team.** `fact_shift_cover` has everybody's missed shifts in one table. Seats
  in `fact_shift_cover.shift_line` begin with their team, `field_` for the
  technicians, and `dim_employee.work_queue` has the team of a person.
- **A shift that is `held` was not always worked.** It says the hour came.
  Who was missing is in `fact_shift_cover`; a seat between two holders has shifts
  and no person.

### What is not here

Repairs, installations, yearly checks and the renewal of service plans are
not billed, and there are no purchases, stock counts, costs or sales tax, so
profit cannot be worked out. Every customer pays the list price, or the price on
its quote. What you can work out is left to you: what a customer owes on a given
day, how long a bill took to be paid, how late a box was. The amounts that are
stored stand on a document: a line, an order, a bill, a payment, a statement's
closing balance, a reminder.

## How to read these tables

This is a star schema. Fact tables record what happened; dimension tables describe who, what and where. A column marked "joins" holds the key of the table it names: join on the two being equal.

**Fact tables** hold one row per thing that happened, with the keys, times and amounts that belong to it.

**Facts over time** hold one row per stretch of time: a stay, a wait, a status held. Where the table gives an end, it is NULL while the stretch is still open. Where a description says "currently", read it as during that row's own stretch.

**Dimension tables** hold one row per person, place or thing, with its latest values.

**Dimensions with history** hold one row per *version*. When a tracked value changed, the old version ended and a new one began, so one key appears on several rows. Joining on the key alone matches every version and counts each fact more than once. Pick one version:

- the latest values: keep the rows whose end column is NULL (`dim_product_price.valid_to`). That is the last version in the data, not today's;
- the values at the time of the fact: keep the version that began at or before the fact's time (`dim_product_price.valid_from`) and had not ended by then.

**The calendar** (`dim_date`) holds one row per day. A column that joins it holds the key of one day.

A list of values under a column is everything the column can hold, and a list of joins is everything it can point at. Some may not occur.

## Tables

| Table | Type | Rows |
| --- | --- | --- |
| [`dim_territory`](#dim_territory) | Dimension | 4 |
| [`dim_city`](#dim_city) | Dimension | 8 |
| [`dim_account`](#dim_account) | Dimension | 607 |
| [`dim_product_category`](#dim_product_category) | Dimension | 9 |
| [`dim_product`](#dim_product) | Dimension | 140 |
| [`dim_order`](#dim_order) | Dimension | 18243 |
| [`fact_order_line`](#fact_order_line) | Fact | 63269 |
| [`dim_employee`](#dim_employee) | Dimension | 69 |
| [`dim_contact`](#dim_contact) | Dimension | 1513 |
| [`dim_opportunity`](#dim_opportunity) | Dimension | 1843 |
| [`dim_quote`](#dim_quote) | Dimension | 1238 |
| [`fact_opportunity_stage`](#fact_opportunity_stage) | Fact over time | 10423 |
| [`dim_product_price`](#dim_product_price) | Dimension with history | 170 |
| [`dim_account_terms`](#dim_account_terms) | Dimension with history | 637 |
| [`fact_account_owner`](#fact_account_owner) | Fact over time | 1019 |
| [`dim_policy`](#dim_policy) | Dimension with history | 11 |
| [`fact_order_status`](#fact_order_status) | Fact over time | 220238 |
| [`fact_credit_hold`](#fact_credit_hold) | Fact over time | 345 |
| [`fact_shipment`](#fact_shipment) | Fact | 21074 |
| [`fact_shipment_status`](#fact_shipment_status) | Fact over time | 64939 |
| [`fact_return`](#fact_return) | Fact | 467 |
| [`dim_invoice`](#dim_invoice) | Dimension | 18392 |
| [`fact_invoice_line`](#fact_invoice_line) | Fact | 62871 |
| [`fact_invoice_status`](#fact_invoice_status) | Fact over time | 194405 |
| [`dim_payment`](#dim_payment) | Dimension | 12889 |
| [`fact_payment_application`](#fact_payment_application) | Fact | 16719 |
| [`fact_credit_note`](#fact_credit_note) | Fact | 552 |
| [`fact_statement`](#fact_statement) | Fact | 7693 |
| [`fact_reminder`](#fact_reminder) | Fact | 10811 |
| [`fact_account_standing`](#fact_account_standing) | Fact over time | 11833 |
| [`dim_support_case`](#dim_support_case) | Dimension | 4115 |
| [`fact_case_event`](#fact_case_event) | Fact | 13192 |
| [`fact_case_status`](#fact_case_status) | Fact over time | 30120 |
| [`fact_case_assignment`](#fact_case_assignment) | Fact over time | 6067 |
| [`dim_conversation`](#dim_conversation) | Dimension | 26288 |
| [`dim_equipment`](#dim_equipment) | Dimension | 1596 |
| [`fact_equipment_status`](#fact_equipment_status) | Fact over time | 9552 |
| [`dim_service_plan`](#dim_service_plan) | Dimension | 507 |
| [`dim_work_order`](#dim_work_order) | Dimension | 3624 |
| [`fact_work_order_status`](#fact_work_order_status) | Fact over time | 46597 |
| [`fact_visit`](#fact_visit) | Fact | 4050 |
| [`fact_part_used`](#fact_part_used) | Fact | 2461 |
| [`fact_job_assignment`](#fact_job_assignment) | Fact over time | 4051 |
| [`dim_truck`](#dim_truck) | Dimension | 12 |
| [`dim_place`](#dim_place) | Dimension | 2756 |
| [`fact_warehouse_task`](#fact_warehouse_task) | Fact over time | 42150 |
| [`fact_absence`](#fact_absence) | Fact | 409 |
| [`fact_shift_cover`](#fact_shift_cover) | Fact | 1536 |
| [`fact_overtime`](#fact_overtime) | Fact | 838 |
| [`fact_payslip`](#fact_payslip) | Fact | 1949 |
| [`fact_vacancy`](#fact_vacancy) | Fact | 10 |
| [`dim_shift_pattern`](#dim_shift_pattern) | Dimension | 125 |
| [`fact_shift`](#fact_shift) | Fact | 20253 |
| [`fact_roster_assignment`](#fact_roster_assignment) | Fact | 133 |
| [`fact_finance_run`](#fact_finance_run) | Fact | 80 |
| [`dim_date`](#dim_date) | Calendar | 639 |

### dim_territory

One sales and service territory: two cities and the towns around them, with its own representatives and technicians.

- `territory_id` (BIGINT): The territory's number.
- `name` (VARCHAR): The territory's name.

### dim_city

One city Cascade delivers to; customers in nearby towns are counted with the city whose delivery round serves them.

- `city_id` (BIGINT): The city's number.
- `name` (VARCHAR): The city's name.
- `state` (VARCHAR): Two-letter state code. Values: `OR`, `WA`.
- `territory_id` (BIGINT, joins `dim_territory.territory_id`): Which `dim_territory` this row belongs to; NULL when there is none in that table.
- `delivered_by` (VARCHAR): How Cascade gets a box there.
  - `own_van`: On one of Cascade's vans, the morning after packing.
  - `carrier_next_day`: By parcel carrier, usually the next working day.
  - `carrier_two_day`: By parcel carrier, two working days.
  - `carrier_over_the_passes`: By parcel carrier over the mountain passes, two working days when the road is clear.
- `drive_time_band` (VARCHAR): How far it is for the technicians of its territory, from the yard where their trucks stand.
  - `next_door`: Under half an hour.
  - `an_hour`: About an hour.
  - `two_hours`: About two hours.
  - `over_the_mountains`: Nearly three hours.

### dim_account

One customer: a business that buys from Cascade on account. One row a customer, as it stands at the end of the data; `dim_account_terms` and `fact_account_owner` have what changed.

- `account_id` (VARCHAR): The customer number, C- and four digits.
- `name` (VARCHAR): The customer's name.
- `account_type` (VARCHAR): What kind of business it is.
  - `café`: A café or coffee bar.
  - `roaster`: Roasts its own coffee and sells it.
  - `bakery-café`: A bakery with a counter for coffee.
  - `hotel-restaurant`: A hotel, inn or restaurant.
  - `office-campus`: Offices, a school or a hospital that serves its own people.
- `tier` (VARCHAR): The customer's standing with Cascade now; it sets payment terms and service priority. Earlier tiers are in `dim_account_terms`.
  - `independent`: Buys at standard terms.
  - `partner`: A steady buyer on agreed terms.
  - `key`: One of the largest; served first, on the longest terms.
- `city_id` (BIGINT, joins `dim_city.city_id`): Which `dim_city` this row belongs to; NULL when there is none in that table.
- `billing_address` (VARCHAR): Where its invoices go.
- `status` (VARCHAR): Where the account stands now. `fact_account_standing` has every status it went through.
  - `onboarding`: The account is being opened, or copied from the old books.
  - `trading`: Nothing it owes is past due.
  - `payment_overdue`: A bill is past its due date, but none is as old as the credit policy allows; orders go on.
  - `on_credit_hold`: A bill is as old as the credit policy allows: new orders wait until it is paid.
  - `back_in_order`: It has paid what was overdue, or what kept it on hold; the credit desk is putting that on file. Orders go on.
  - `leaving`: The customer has had enough of Cascade and buys elsewhere: it orders nothing more, and what it has ordered is delivered and paid for.
  - `closing_the_account`: Nothing is owed on its orders; the credit desk is closing the account.
  - `winding_up`: The customer has no money; the credit desk waits to hear what becomes of the business. It pays nothing and orders nothing.
  - `account_closed`: The account is closed, and anything it still owed is written off.
- `opened_at` (TIMESTAMP): When the account was opened; for most customers, years before the first order in this data.
- `credit_limit_cents` (BIGINT): How much it may owe, in cents, before new orders wait. [cents]
- `pays_by` (VARCHAR): How it pays.
  - `bank_transfer`: From its bank.
  - `card`: By card.
  - `check`: A check in the mail.
- `payment_day` (VARCHAR): The day it makes its payments.
  - `any_day`: Whenever there is something to pay.
  - `monday`: Mondays.
  - `tuesday`: Tuesdays.
  - `wednesday`: Wednesdays.
  - `thursday`: Thursdays.
  - `friday`: Fridays.
  - `month_end`: One run a month, on its last business day.
- `sales_rep_id` (VARCHAR, joins `dim_employee.employee_id`): The representative who looks after the customer now. Empty on a customer nobody looks after: an account that is closed, or one whose representative has left and nobody has taken over yet. An inner join to `dim_employee` drops those customers.
- `won_by_opportunity_id` (BIGINT, joins `dim_opportunity.opportunity_id`): The opportunity that won the customer; empty on customers from before 2025-10-01.
- `billing_contact_id` (BIGINT, joins `dim_contact.contact_id`): Who there gets the bills, statements and reminders.
- `daily_contact_id` (BIGINT, joins `dim_contact.contact_id`): Who runs the place day to day, and gets in touch when a machine fails.
- `main_site_id` (BIGINT, joins `dim_place.place_id`): Its main site.

### dim_product_category

One section of the catalog.

- `product_category_id` (BIGINT): The section's number.
- `name` (VARCHAR): The section's name.
- `serviceable` (BOOLEAN): Whether Cascade installs and repairs what is sold here.
- `cannot_wait` (BOOLEAN): Whether a café has to close, or throw food away, when one of these stops.
- `kept_in` (VARCHAR): The kind of place at a site where it stands; empty on what is not a machine.
  - `counter`: Behind the counter, where it is used.
  - `back_room`: Out of sight, in the back room or the kitchen.

### dim_product

One thing in the catalog: a machine, a part, a case of cups or a service plan.

- `product_id` (BIGINT): The product's number.
- `name` (VARCHAR): The name in the catalog, with its size or pack.
- `product_category_id` (BIGINT, joins `dim_product_category.product_category_id`): Which `dim_product_category` this row belongs to; NULL when there is none in that table.
- `maker` (VARCHAR): Who makes it; Generic for parts that fit many makers' machines.
- `product_line` (VARCHAR): The maker's product line; empty where it has none.
- `fits_category_id` (BIGINT, joins `dim_product_category.product_category_id`): The kind of machine a part is for, or a service plan covers; empty on a few generic parts and on everything else. A second key to the same table: join `dim_product_category` once for each.
- `list_price_cents` (BIGINT): The catalog price of one now, in cents. Earlier prices are in `dim_product_price`; what a customer paid is on `fact_order_line`. [cents]

### dim_order

One order from a customer, as it stands at the end of the data. The goods are on `fact_order_line`, and every status it went through on `fact_order_status`.

- `order_id` (VARCHAR): The order number, SO- and six digits.
- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `placed_at` (TIMESTAMP): When the order was placed.
- `placed_date_key` (INTEGER, joins `dim_date.date_key`): The day of `placed_at`, as `yyyymmdd`.
- `channel` (VARCHAR): How the order came in.
  - `web`: On the website.
  - `phone`: By phone to the sales floor, or left on its answering machine on a holiday.
  - `rep`: Given to the representative on a visit, or left for them in a message.
- `status` (VARCHAR): Where the order stands now. A customer may still owe money on an order that arrived months ago.
  - `order_placed`: Just in: the lines are being written down.
  - `added_up`: The goods are added up and held against the minimum for free delivery.
  - `adding_to_it`: The customer is adding something to reach the minimum.
  - `credit_checked`: The customer's credit and the stock are being looked up.
  - `on_credit_hold`: Waiting until the customer has paid its old bills, or owes less than its limit; nothing is picked.
  - `awaiting_stock`: What is left to send is on its way from the maker.
  - `released_to_warehouse`: On the pick list, waiting for a picker.
  - `asking_to_cancel`: The customer has rung or written: they no longer want it.
  - `picking`: A picker is walking the aisles for it.
  - `picked`: In a tote at the packing area, waiting for a packer.
  - `being_packed`: On a packing bench.
  - `packed`: Boxed and labelled, on the shipping dock.
  - `being_billed`: The last box has just left; the bill for the whole order is raised. A lost box sent again is not billed twice.
  - `out_for_delivery`: All of it has left the warehouse.
  - `delivery_failed`: The driver found nobody there; the customer is being rung.
  - `redelivery_booked`: To be taken round again.
  - `delivered`: With the customer, who is unpacking it.
  - `wrong_item_reported`: The customer says something in the box is not what they ordered.
  - `returned`: The wrong goods are back; the customer waits for the credit note.
  - `invoiced`: The customer's bookkeeper is holding the bill against what arrived.
  - `bill_queried`: The customer has asked support about the bill and is not paying it until somebody has explained it.
  - `charge_to_come_off`: Support has agreed to take the delivery charge off; the finance office is to write the credit note.
  - `charge_coming_off`: The credit note is being written; the delivery charge comes off the bill and off the account.
  - `awaiting_payment`: Everything is as it should be but the money.
  - `part_paid`: The customer has paid the first line.
  - `paid`: Paid for, or credited in full.
  - `written_off`: The customer went out of business without paying all of it.
  - `cancelled_before_pick`: Called off before anyone picked it.
- `amount_cents` (BIGINT): The goods on it, in cents: the sum of its lines. [cents]
- `delivery_charge_cents` (BIGINT): What was charged for delivery, in cents, when the goods came to less than the free-delivery minimum; 0 otherwise. [cents]
- `hold_reason` (VARCHAR): Why the order is held for credit now. Empty on every other order, those that were held once and went on included: `fact_credit_hold` has every hold there ever was.
  - `overdue`: The customer had a bill older than the policy allows.
  - `over_limit`: The customer owed more than its credit limit.
- `pick_priority` (BIGINT): Which orders the warehouse takes first: 3 for key accounts, 2 for partners, 1 for the rest.
- `sales_rep_id` (VARCHAR, joins `dim_employee.employee_id`): The representative who looked after the customer when the order was placed. Empty when nobody did: theirs had left, and no colleague had taken the customer over yet. It does not change when the customer gets another representative.
- `quote_id` (BIGINT, joins `dim_quote.quote_id`): The accepted quote the order was written from; empty on an everyday order.
- `placed_by_contact_id` (BIGINT, joins `dim_contact.contact_id`): Who at the customer placed it.
- `deliver_to_site_id` (BIGINT, joins `dim_place.place_id`): The site the goods go to.

### fact_order_line

One product on an order: how many, at what price.

- `order_id` (VARCHAR, joins `dim_order.order_id`): Which `dim_order` this row belongs to; NULL when there is none in that table.
- `line_number` (BIGINT): Its place on the order, from 1.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer who ordered.
- `product_id` (BIGINT, joins `dim_product.product_id`): Which `dim_product` this row belongs to; NULL when there is none in that table.
- `quantity` (BIGINT): How many: one of a few pack sizes.
- `unit_price_cents` (BIGINT): The price of one, in cents: the catalog's when it was ordered, or the quote's on the product a quote offered. [cents]
- `line_amount_cents` (BIGINT): Quantity times price, in cents. [cents]
- `back_ordered` (BOOLEAN): Whether it was out of stock when it was ordered; such lines follow in a second box.

### dim_employee

One person who works, or has worked, for Cascade.

- `employee_id` (VARCHAR): The staff number, E- and four digits.
- `name` (VARCHAR): The person's name.
- `job_title` (VARCHAR): The job title.
- `department` (VARCHAR): The department's name.
- `manager_id` (VARCHAR, joins `dim_employee.employee_id`): Whom they report to: a key to this same table. Empty for the general manager.
- `territory_id` (BIGINT, joins `dim_territory.territory_id`): The territory they work.
- `status` (VARCHAR): Whether they are working, ill, on leave or gone, now.
  - `hired`: It is their first morning, or for established staff the first morning of the new system.
  - `paperwork`: Being put on the payroll and into the team's channel.
  - `in_training`: Learning the job beside a colleague; not on the roster yet.
  - `joining_roster`: Taking their seat on the roster.
  - `working`: In the job, on shift or off.
  - `in_a_review`: Sitting down with their manager to talk about how things are going.
  - `off_sick`: Ill and away from work.
  - `on_leave`: On holiday.
  - `serving_notice`: Working out their last weeks; everyone leaves at the end of a pay period.
  - `leaving_roster`: Handing in the keys: off the roster and the payroll, and the seat is declared vacant.
  - `resigned`: Left of their own accord.
  - `dismissed`: Let go. Nobody in these records was.
- `hired_at` (TIMESTAMP): Their first day.
- `left_at` (TIMESTAMP): Their last day; empty while they work here.
- `leaving_reason` (VARCHAR): Why they left or are leaving; empty on everyone else.
  - `better_offer`: They were offered a better job.
  - `worn_out`: They had had enough of the work.
  - `dismissed`: Cascade let them go. Nobody in these records was.
- `work_queue` (VARCHAR): The line of work they take from: a support pod, a territory's repairs, a warehouse line. Values: `front_office`, `sales_metro`, `sales_valley`, `sales_coast_gorge`, `sales_central_south`, `dispatch_desk`, `ar_desk`, `credit_desk`, `payroll_desk`, `people_desk`, `support_senior`, `support_pod_a`, `support_pod_b`, `field_metro`, `field_valley`, `field_coast_gorge`, `field_central_south`, `warehouse_receiving`, `warehouse_pick`, `warehouse_pack`, `warehouse_shipping`.
- `shift_line` (VARCHAR): Their seat on the roster. `dim_shift_pattern` has the shifts of each seat. Values: `front_office_1`, `front_office_2`, `front_office_3`, `front_office_4`, `sales_metro_1`, `sales_metro_2`, `sales_metro_3`, `sales_valley_1`, `sales_valley_2`, `sales_coast_gorge_1`, `sales_coast_gorge_2`, `sales_central_south_1`, `sales_central_south_2`, `sales_central_south_3`, `dispatch_desk_1`, `dispatch_desk_2`, `ar_desk_1`, `ar_desk_2`, `ar_desk_3`, `credit_desk_1`, `payroll_desk_1`, `people_desk_1`, `people_desk_2`, `support_senior_1`, `support_senior_2`, `support_pod_a_1`, `support_pod_a_2`, `support_pod_a_3`, `support_pod_a_4`, `support_pod_b_1`, `support_pod_b_2`, `support_pod_b_3`, `field_metro_1`, `field_metro_2`, `field_metro_3`, `field_metro_4`, `field_valley_1`, `field_valley_2`, `field_valley_3`, `field_coast_gorge_1`, `field_coast_gorge_2`, `field_central_south_1`, `field_central_south_2`, `field_central_south_3`, `warehouse_receiving_1`, `warehouse_receiving_2`, `warehouse_receiving_3`, `warehouse_pick_1`, `warehouse_pick_2`, `warehouse_pick_3`, `warehouse_pick_4`, `warehouse_pick_5`, `warehouse_pick_6`, `warehouse_pick_7`, `warehouse_pack_1`, `warehouse_pack_2`, `warehouse_pack_3`, `warehouse_pack_4`, `warehouse_shipping_1`, `warehouse_shipping_2`.
- `crew` (VARCHAR): The part of the day they work: early, late or an office day.
  - `early`: Starts at seven.
  - `late`: Starts at ten.
  - `day`: Works the middle of the day.
- `pay_grade` (VARCHAR): Their pay grade, G1 lowest. No role starts on G1, so nobody here holds it. Values: `G1`, `G2`, `G3`, `G4`, `G5`, `G6`, `G7`, `G8`.
- `biweekly_pay_cents` (BIGINT): Their pay for two weeks, in cents. [cents]

### dim_contact

One person at a customer, or at a business sales has talked to.

- `contact_id` (BIGINT): The person's number.
- `name` (VARCHAR): The person's name.
- `role` (VARCHAR): What they do there. Where one person holds two jobs, the first of owner, manager, bookkeeper.
  - `owner`: Owns the business, or answers for it.
  - `manager`: Runs the place day to day.
  - `bookkeeper`: Pays the bills.
- `business_name` (VARCHAR): The business they are at, by name, customer or not.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer they work for; empty while their business is not one.

### dim_opportunity

One chance of a sale, from the first call or message to a yes, a no or silence. `fact_opportunity_stage` has every stage it went through.

- `opportunity_id` (BIGINT): The opportunity's number.
- `opened_at` (TIMESTAMP): When it came in.
- `opened_date_key` (INTEGER, joins `dim_date.date_key`): The day of `opened_at`, as `yyyymmdd`.
- `business_name` (VARCHAR): Whom it is with, customer or not.
- `business_type` (VARCHAR): What kind of business it is.
  - `café`: A café or coffee bar.
  - `roaster`: Roasts its own coffee and sells it.
  - `bakery-café`: A bakery with a counter for coffee.
  - `hotel-restaurant`: A hotel, inn or restaurant.
  - `office-campus`: Offices, a school or a hospital that serves its own people.
- `city_id` (BIGINT, joins `dim_city.city_id`): Which `dim_city` this row belongs to; NULL when there is none in that table.
- `raised_by_account_id` (VARCHAR, joins `dim_account.account_id`): The customer who raised it; empty when it came from a business that was not a customer yet.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer it is with. A business that was not a customer has one only from the day its account was opened, so it is empty where nothing came of it.
- `sales_rep_id` (VARCHAR, joins `dim_employee.employee_id`): The representative whose opportunity it is.
- `contact_id` (BIGINT, joins `dim_contact.contact_id`): The person there the representative talks to; empty until they have talked.
- `source` (VARCHAR): How it came to Cascade.
  - `website`: A message through the website.
  - `phone`: A call to the sales floor.
  - `referral`: Sent by another café.
  - `trade_show`: A card left at a trade show.
  - `rep_visit`: Came up on a representative's visit.
- `interest_type` (VARCHAR): What sort of thing they want.
  - `equipment`: A machine, or a pair.
  - `supplies`: Cups, cleaners and the like by the half dozen or the dozen.
  - `service_plan`: A service plan.
- `product_id` (BIGINT, joins `dim_product.product_id`): What they want, as the representative understands it; empty until they have talked.
- `quantity` (BIGINT): How many of it.
- `expected_value_cents` (BIGINT): What the sale would bring, in cents: the list price of what they want, or the amount of the quote once there is one for it. Empty until they have talked. [cents]
- `latest_quote_id` (BIGINT, joins `dim_quote.quote_id`): The latest quote; empty where none was written.
- `equipment_id` (BIGINT, joins `dim_equipment.equipment_id`): The machine a service plan is wanted for; empty when it is about something else, and until they have talked.
- `status` (VARCHAR): The stage it is in now. A finished one is won, lost or went_quiet.
  - `lead_received`: A name and a wish; a representative is to call them back.
  - `ringing_them_back`: The representative's turn to ring them; when the representative is away, another day.
  - `hearing_them_out`: They say what they want, and how many of it.
  - `putting_it_in_words`: The representative is noting which product it comes down to.
  - `rep_qualifying`: The representative is finding out whether it suits them and whether they mean it.
  - `demo_booked`: They are to try it, at their own counter or at Cascade's.
  - `day_of_the_demo`: The representative is to show it to them; when the representative is away, another day.
  - `quote_to_write`: They want a price; the quote waits until its representative is at work.
  - `quote_being_written`: The representative is writing the quote.
  - `quote_sent`: The quote is in their inbox.
  - `customer_deciding`: They have the quote and are thinking it over.
  - `quote_has_run_out`: The quote's last day has gone by without an answer; the representative is trying to reach them.
  - `signing_up`: They have said yes; their account is being opened.
  - `won`: Sold: the quote has become an order.
  - `lost`: They said no, or it made no sense.
  - `went_quiet`: They stopped answering.
- `lost_reason` (VARCHAR): Why it was lost. Empty on every other, those that went quiet included.
  - `not_a_fit`: What Cascade sells did not suit them.
  - `too_dear`: The price was too high.
  - `bought_elsewhere`: They bought from somebody else.
  - `put_off`: They put it off.
  - `out_of_business`: They closed. Nothing in these records was lost for it.
  - `had_enough`: A customer that turned its back on Cascade. Nothing in these records was lost for it.

### dim_quote

One offer in writing: so many of one product at the price of the day, good until a date.

- `quote_id` (BIGINT): The quote's number.
- `opportunity_id` (BIGINT, joins `dim_opportunity.opportunity_id`): Which `dim_opportunity` this row belongs to; NULL when there is none in that table.
- `business_name` (VARCHAR): Whom it is for, customer or not.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer it is for; on a business that was not one, empty unless this is the quote it signed.
- `sales_rep_id` (VARCHAR, joins `dim_employee.employee_id`): The representative who wrote it.
- `contact_id` (BIGINT, joins `dim_contact.contact_id`): The person it was sent to.
- `product_id` (BIGINT, joins `dim_product.product_id`): Which `dim_product` this row belongs to; NULL when there is none in that table.
- `quantity` (BIGINT): How many.
- `unit_price_cents` (BIGINT): The price of one, in cents: the catalog's when the quote was written, and kept for as long as the quote is open. [cents]
- `amount_cents` (BIGINT): Quantity times price, in cents. [cents]
- `written_at` (TIMESTAMP): When it was begun.
- `sent_at` (TIMESTAMP): When it was sent; empty while it is being written.
- `sent_date_key` (INTEGER, joins `dim_date.date_key`): The day of `sent_at`, as `yyyymmdd`.
- `valid_until` (TIMESTAMP): When it runs out.
- `status` (VARCHAR): What became of it.
  - `being_written`: The representative is writing it, at today's price.
  - `with_the_customer`: Sent, open, and waiting for an answer.
  - `accepted`: They said yes; the order is still to be written.
  - `ordered`: It has become an order.
  - `turned_down`: They said no.
  - `replaced`: A newer quote took its place.
  - `run_out`: Its last day went by without an answer.
- `conversation_id` (BIGINT, joins `dim_conversation.conversation_id`): The email it went out in.

### fact_opportunity_stage

One stage of one opportunity, from its beginning to its end. A stage can come more than once: a customer who wants something else sends the opportunity back.

- `opportunity_id` (BIGINT, joins `dim_opportunity.opportunity_id`): Which `dim_opportunity` this row belongs to; NULL when there is none in that table.
- `status` (VARCHAR): The stage.
  - `lead_received`: A name and a wish; a representative is to call them back.
  - `ringing_them_back`: The representative's turn to ring them; when the representative is away, another day.
  - `hearing_them_out`: They say what they want, and how many of it.
  - `putting_it_in_words`: The representative is noting which product it comes down to.
  - `rep_qualifying`: The representative is finding out whether it suits them and whether they mean it.
  - `demo_booked`: They are to try it, at their own counter or at Cascade's.
  - `day_of_the_demo`: The representative is to show it to them; when the representative is away, another day.
  - `quote_to_write`: They want a price; the quote waits until its representative is at work.
  - `quote_being_written`: The representative is writing the quote.
  - `quote_sent`: The quote is in their inbox.
  - `customer_deciding`: They have the quote and are thinking it over.
  - `quote_has_run_out`: The quote's last day has gone by without an answer; the representative is trying to reach them.
  - `signing_up`: They have said yes; their account is being opened.
  - `won`: Sold: the quote has become an order.
  - `lost`: They said no, or it made no sense.
  - `went_quiet`: They stopped answering.
- `began_at` (TIMESTAMP): When this status began.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When the next status began. Empty while it lasts: nothing came after it before the data ends.

### dim_product_price

One catalog price of one product, for as long as it stood. A product whose price never changed has one row.

One row per version, from `valid_from` until `valid_to` (NULL on the latest).

- `product_id` (BIGINT): The product's number, as in `dim_product`.
- `list_price_cents` (BIGINT): The catalog price of one, in cents. [cents]
- `valid_from` (TIMESTAMP): When this price began; the first price of every product begins with the data.
- `valid_to` (TIMESTAMP): When the next price began; empty on the price that stands now.

### dim_account_terms

One version of a customer's tier and credit limit, for as long as both stood. Most customers have one row.

One row per version, from `valid_from` until `valid_to` (NULL on the latest).

- `account_id` (VARCHAR): The customer number, as in `dim_account`.
- `tier` (VARCHAR): The customer's standing with Cascade in this period.
  - `independent`: Buys at standard terms.
  - `partner`: A steady buyer on agreed terms.
  - `key`: One of the largest; served first, on the longest terms.
- `credit_limit_cents` (BIGINT): How much it might owe in this period, in cents, before new orders waited. [cents]
- `valid_from` (TIMESTAMP): When this version began: the start of the data, or the day the account was opened.
- `valid_to` (TIMESTAMP): When the next version began; empty on the version that stands now.

### fact_account_owner

Who looked after a customer, and from when to when. A period with no employee_id is one in which nobody did: between a representative who left and the colleague who took over, or after the account was closed.

- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): The representative of this period. Empty is an answer here, not a gap in the data: nobody looked after the customer.
- `owned_from` (TIMESTAMP): When the period began.
- `owned_from_date_key` (INTEGER, joins `dim_date.date_key`): The day of `owned_from`, as `yyyymmdd`.
- `owned_to` (TIMESTAMP): When the next period began; empty on the period that lasts to the end of the data.

### dim_policy

One version of one company policy, for as long as it stood. Five policies share the table, so a column is empty on the policies it does not belong to. Read a policy as it was on the day of the thing you judge by it.

One row per version, from `valid_from` until `valid_to` (NULL on the latest).

- `policy_id` (BIGINT): The policy's number.
- `name` (VARCHAR): The policy's name: Price book, Credit policy, Support policy, Sales policy or Dispatch policy.
- `espresso_machines_index` (BIGINT): List-price index of espresso machines; 100 is the price on 2025-10-01.
- `grinders_index` (BIGINT): List-price index of grinders; 100 is the price on 2025-10-01.
- `brewers_index` (BIGINT): List-price index of brewers; 100 is the price on 2025-10-01.
- `water_filtration_index` (BIGINT): List-price index of water filtration; 100 is the price on 2025-10-01.
- `refrigeration_ice_index` (BIGINT): List-price index of refrigeration and ice; 100 is the price on 2025-10-01.
- `parts_index` (BIGINT): List-price index of parts and spares; 100 is the price on 2025-10-01.
- `cleaning_index` (BIGINT): List-price index of cleaning supplies; 100 is the price on 2025-10-01.
- `smallwares_index` (BIGINT): List-price index of smallwares and consumables; 100 is the price on 2025-10-01.
- `service_plans_index` (BIGINT): List-price index of service plans; 100 is the price on 2025-10-01.
- `independent_terms_days` (BIGINT): How long an independent account has to pay an invoice, in days. [days]
- `partner_terms_days` (BIGINT): How long a partner account has to pay an invoice, in days. [days]
- `key_terms_days` (BIGINT): How long a key account has to pay an invoice, in days. [days]
- `hold_after_days` (BIGINT): An account with an invoice this many days past due goes on credit hold. [days]
- `low_first_response_hours` (BIGINT): Target time to the first response on a low-priority case, in hours. [hours]
- `normal_first_response_hours` (BIGINT): Target time to the first response on a normal-priority case, in hours. [hours]
- `priority_first_response_hours` (BIGINT): Target time to the first response on a priority case, in hours. [hours]
- `low_resolution_days` (BIGINT): Target time to resolve a low-priority case, in days. [days]
- `normal_resolution_days` (BIGINT): Target time to resolve a normal-priority case, in days. [days]
- `priority_resolution_days` (BIGINT): Target time to resolve a priority case, in days. [days]
- `free_delivery_minimum_cents` (BIGINT): Orders of at least this amount, in cents, are delivered free. [cents]
- `delivery_charge_cents` (BIGINT): What the delivery of a smaller order costs the customer, in cents. [cents]
- `quote_validity_days` (BIGINT): How long a quote stays open, in days. [days]
- `low_arrival_window_days` (BIGINT): How soon a technician is promised on a low-priority job, in days. [days]
- `normal_arrival_window_days` (BIGINT): How soon a technician is promised on a normal-priority job, in days. [days]
- `priority_arrival_window_days` (BIGINT): How soon a technician is promised on a priority job, in days. [days]
- `field_shift_hours` (BIGINT): Length of a field technician's shift. [hours]
- `valid_from` (TIMESTAMP): When this version came into force; the first version of every policy begins with the data.
- `valid_to` (TIMESTAMP): When the next version came into force; empty on the version that stands now.

### fact_order_status

One status of one order, from its beginning to its end: the whole way of every order, one row a step. Turned on its side, with a column for each milestone, it is the accumulating snapshot of order to cash.

- `order_id` (VARCHAR, joins `dim_order.order_id`): Which `dim_order` this row belongs to; NULL when there is none in that table.
- `status` (VARCHAR): The status. One that took no time has no row: an order that found a picker free never shows as waiting for one.
  - `order_placed`: Just in: the lines are being written down.
  - `added_up`: The goods are added up and held against the minimum for free delivery.
  - `adding_to_it`: The customer is adding something to reach the minimum.
  - `credit_checked`: The customer's credit and the stock are being looked up.
  - `on_credit_hold`: Waiting until the customer has paid its old bills, or owes less than its limit; nothing is picked.
  - `awaiting_stock`: What is left to send is on its way from the maker.
  - `released_to_warehouse`: On the pick list, waiting for a picker.
  - `asking_to_cancel`: The customer has rung or written: they no longer want it.
  - `picking`: A picker is walking the aisles for it.
  - `picked`: In a tote at the packing area, waiting for a packer.
  - `being_packed`: On a packing bench.
  - `packed`: Boxed and labelled, on the shipping dock.
  - `being_billed`: The last box has just left; the bill for the whole order is raised. A lost box sent again is not billed twice.
  - `out_for_delivery`: All of it has left the warehouse.
  - `delivery_failed`: The driver found nobody there; the customer is being rung.
  - `redelivery_booked`: To be taken round again.
  - `delivered`: With the customer, who is unpacking it.
  - `wrong_item_reported`: The customer says something in the box is not what they ordered.
  - `returned`: The wrong goods are back; the customer waits for the credit note.
  - `invoiced`: The customer's bookkeeper is holding the bill against what arrived.
  - `bill_queried`: The customer has asked support about the bill and is not paying it until somebody has explained it.
  - `charge_to_come_off`: Support has agreed to take the delivery charge off; the finance office is to write the credit note.
  - `charge_coming_off`: The credit note is being written; the delivery charge comes off the bill and off the account.
  - `awaiting_payment`: Everything is as it should be but the money.
  - `part_paid`: The customer has paid the first line.
  - `paid`: Paid for, or credited in full.
  - `written_off`: The customer went out of business without paying all of it.
  - `cancelled_before_pick`: Called off before anyone picked it.
- `began_at` (TIMESTAMP): When this status began.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When the next status began. Empty while it lasts: nothing came after it before the data ends.

### fact_credit_hold

One time an order was held for credit, and why. `dim_order.hold_reason` has a reason only while the hold lasts, so the holds that are over are here and not there. An order that was never held has no row.

- `order_id` (VARCHAR, joins `dim_order.order_id`): Which `dim_order` this row belongs to; NULL when there is none in that table.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer whose order was held.
- `reason` (VARCHAR): Why it was held: overdue (an old bill was not paid) or over_limit (the customer owed as much as it may).
- `held_from` (TIMESTAMP): When the hold began.
- `held_from_date_key` (INTEGER, joins `dim_date.date_key`): The day of `held_from`, as `yyyymmdd`.
- `held_to` (TIMESTAMP): When it ended, the order let go or called off; empty on a hold that lasts to the end of the data.

### fact_shipment

One box or pallet on its way to a customer. An order with lines out of stock goes in two, and a lost one is sent again.

- `order_id` (VARCHAR, joins `dim_order.order_id`): Which `dim_order` this row belongs to; NULL when there is none in that table.
- `shipment_number` (BIGINT): Its place among the order's shipments, from 1.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer it goes to.
- `deliver_to_site_id` (BIGINT, joins `dim_place.place_id`): The site it goes to.
- `carrier` (VARCHAR): Who takes it; empty until it leaves.
  - `own_van`: One of Cascade's vans.
  - `parcel_carrier`: The parcel carrier.
- `status` (VARCHAR): Where the box stands now.
  - `packed`: On the shipping dock, waiting for a van or for the carrier's afternoon collection.
  - `out_for_delivery`: On a van or with the parcel carrier.
  - `over_the_passes`: With the parcel carrier, on the road over the mountains to Central Oregon.
  - `held_up_on_the_road`: It should have been there by now and stands on the far side of a pass; the customer has asked support where it is.
  - `nowhere_to_be_found`: It should have been there by now and the carrier cannot say where it is; the customer has asked support.
  - `delivery_failed`: Nobody was there to take it; it goes out again on the next round.
  - `asked_about`: Nobody was there to take it, the customer has asked support about it, and it goes out again on the next round.
  - `delivered`: Handed over at the customer's site.
  - `lost_by_carrier`: The carrier cannot find it.
- `packed_at` (TIMESTAMP): When it was packed.
- `packed_date_key` (INTEGER, joins `dim_date.date_key`): The day of `packed_at`, as `yyyymmdd`.
- `promised_by` (TIMESTAMP): When the customer was told it would be there.
- `delivered_at` (TIMESTAMP): When it arrived; empty until then.
- `delivered_date_key` (INTEGER, joins `dim_date.date_key`): The day of `delivered_at`, as `yyyymmdd`.
- `replacement_sent` (BOOLEAN): Whether this box was lost and another was sent in its place; true on the lost box, not on the one that replaced it.

### fact_shipment_status

One status of one box, from its beginning to its end.

- `order_id` (VARCHAR, joins `dim_order.order_id`): Which `dim_order` this row belongs to; NULL when there is none in that table.
- `shipment_number` (BIGINT): Its place among the order's shipments, from 1.
- `status` (VARCHAR): The status.
  - `packed`: On the shipping dock, waiting for a van or for the carrier's afternoon collection.
  - `out_for_delivery`: On a van or with the parcel carrier.
  - `over_the_passes`: With the parcel carrier, on the road over the mountains to Central Oregon.
  - `held_up_on_the_road`: It should have been there by now and stands on the far side of a pass; the customer has asked support where it is.
  - `nowhere_to_be_found`: It should have been there by now and the carrier cannot say where it is; the customer has asked support.
  - `delivery_failed`: Nobody was there to take it; it goes out again on the next round.
  - `asked_about`: Nobody was there to take it, the customer has asked support about it, and it goes out again on the next round.
  - `delivered`: Handed over at the customer's site.
  - `lost_by_carrier`: The carrier cannot find it.
- `began_at` (TIMESTAMP): When this status began.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When the next status began. Empty while it lasts: nothing came after it before the data ends.

### fact_return

A customer's word that something in the box is not what they ordered, and what became of it. `fact_credit_note` has the money, under the same invoice_id.

- `return_id` (BIGINT): The return's number.
- `order_id` (VARCHAR, joins `dim_order.order_id`): Which `dim_order` this row belongs to; NULL when there is none in that table.
- `line_number` (BIGINT): The line of the order the customer says is wrong.
- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `invoice_id` (VARCHAR, joins `dim_invoice.invoice_id`): The bill for that order.
- `case_id` (VARCHAR, joins `dim_support_case.case_id`): The support case in which it was reported.
- `reason` (VARCHAR): What the customer says is wrong.
  - `wrong_product`: Another product altogether.
  - `wrong_size`: The right product in another size.
  - `wrong_pack`: The right product in another pack.
- `status` (VARCHAR): What became of it.
  - `requested`: Reported; nobody in support has taken it up yet.
  - `being_checked`: The pick list is being checked and the goods are to come back.
  - `received_back`: In the returns cage, being looked at.
  - `credit_agreed`: The credit note is being written; the line comes off the bill and off the account.
  - `credited`: The customer has the credit note.
  - `refused`: Nothing is credited: the pick list shows it is what was ordered, or the customer has gone out of business and the whole bill is written off.
- `reported_at` (TIMESTAMP): When the customer reported it.
- `reported_date_key` (INTEGER, joins `dim_date.date_key`): The day of `reported_at`, as `yyyymmdd`.

### dim_invoice

One bill to a customer, as it stands at the end of the data: for an order, raised as its last box leaves, or carried over from before 2025-10-01 as one sum, without lines. Repairs, yearly checks and the renewal of plans are on none.

- `invoice_id` (VARCHAR): The bill's number, INV- and six digits.
- `order_id` (VARCHAR, joins `dim_order.order_id`): The order it bills; empty on a bill carried over from before 2025-10-01.
- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `issued_at` (TIMESTAMP): When it was raised.
- `issued_date_key` (INTEGER, joins `dim_date.date_key`): The day of `issued_at`, as `yyyymmdd`.
- `due_at` (TIMESTAMP): When it is due.
- `due_date_key` (INTEGER, joins `dim_date.date_key`): The day of `due_at`, as `yyyymmdd`.
- `amount_cents` (BIGINT): What it comes to, in cents: its lines and the delivery charge. [cents]
- `delivery_charge_cents` (BIGINT): What it charges for delivery, in cents, beside its lines. [cents]
- `balance_cents` (BIGINT): What is still owed on it now, in cents. Falls when a payment is posted, a credit note is written or the bill is written off. [cents]
- `aging_bucket_days` (BIGINT): Which 15-day step of lateness it was in (0, 15, 30, ...), the last night the bill was looked at. It stands still once nothing is owed, so a paid bill keeps its last step; how late a bill really is runs from due_at. [days]
- `status` (VARCHAR): Where the bill stands now.
  - `being_written`: The bill is being added up and put on the customer's account, on the terms of the day.
  - `issued`: Sent; the customer has not had all the goods yet, or something about them is still being put right.
  - `awaiting_payment`: The customer has it and has not passed it for payment.
  - `reminder_in_the_mail`: A reminder has come; whoever keeps the customer's books has yet to open it and look the bill up.
  - `payment_promised`: Passed for payment: it goes into the customer's next payment.
  - `first_line_promised`: Its first line goes into the customer's next payment; the rest is to follow.
  - `settling`: The payment is in and waits to be posted.
  - `settling_first_part`: The payment for the first line is in and waits to be posted.
  - `part_paid`: The first line is paid, the rest is owed.
  - `paid`: Nothing is owed on it any more: paid, or paid and credited.
  - `written_off`: The customer is gone; what was owed on it is lost.

### fact_invoice_line

One product on a bill. An order is on one bill and a line keeps its number, so order_id and line_number find the same line in `fact_order_line`. Orders that were called off, or whose last box has not left, have no bill yet, and bills carried over from before 2025-10-01 have no lines.

- `invoice_id` (VARCHAR, joins `dim_invoice.invoice_id`): Which `dim_invoice` this row belongs to; NULL when there is none in that table.
- `line_number` (BIGINT): Its place on the bill, from 1; the same as on the order.
- `order_id` (VARCHAR, joins `dim_order.order_id`): The order the bill is for.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer who was billed.
- `product_id` (BIGINT, joins `dim_product.product_id`): Which `dim_product` this row belongs to; NULL when there is none in that table.
- `billed_date_key` (INTEGER, joins `dim_date.date_key`): A day, as `yyyymmdd`.
- `quantity` (BIGINT): How many.
- `unit_price_cents` (BIGINT): The price of one when it was ordered, in cents. [cents]
- `line_amount_cents` (BIGINT): Quantity times price, in cents. [cents]

### fact_invoice_status

One status of one bill in one of three processes that run side by side: collection (the money), aging (in its terms or past due) and dunning (the reminders). Keep one process, or a bill is counted three times.

- `invoice_id` (VARCHAR, joins `dim_invoice.invoice_id`): Which `dim_invoice` this row belongs to; NULL when there is none in that table.
- `process` (VARCHAR): Which of the three processes the row belongs to.
  - `collection`: One bill, from the day it is raised to the day nothing is owed on it.
  - `aging`: How far past its due date a bill is.
  - `dunning`: The reminders about one bill: one each reminder run, every second Tuesday, until it is paid and the payment is posted.
- `status` (VARCHAR): The status in that process. aging turns past_due in the night of the due date.
  - `being_written`: The bill is being added up and put on the customer's account, on the terms of the day.
  - `issued`: Sent; the customer has not had all the goods yet, or something about them is still being put right.
  - `awaiting_payment`: The customer has it and has not passed it for payment.
  - `reminder_in_the_mail`: A reminder has come; whoever keeps the customer's books has yet to open it and look the bill up.
  - `payment_promised`: Passed for payment: it goes into the customer's next payment.
  - `first_line_promised`: Its first line goes into the customer's next payment; the rest is to follow.
  - `settling`: The payment is in and waits to be posted.
  - `settling_first_part`: The payment for the first line is in and waits to be posted.
  - `part_paid`: The first line is paid, the rest is owed.
  - `paid`: Nothing is owed on it any more: paid, or paid and credited.
  - `written_off`: The customer is gone; what was owed on it is lost.
  - `in_terms`: Not due yet.
  - `past_due`: Its due date has gone by.
  - `no_longer_owed`: Nothing is owed on it any more.
  - `not_due`: No reason to write.
  - `awaiting_first_reminder`: Past due, and on the list for the next reminder run.
  - `first_reminder`: The first reminder is out.
  - `awaiting_second_reminder`: Reminded once, and on the list for the next run.
  - `second_reminder`: The second reminder is out.
  - `awaiting_final_demand`: Reminded twice, and on the list for the next run.
  - `final_demand`: The final demand is out.
  - `settled`: Nothing is owed on the bill any more: it is paid, credited or written off.
  - `with_collections`: Three letters were not enough; the credit desk went on by phone. It stays so after the bill has been paid or written off.
- `began_at` (TIMESTAMP): When this status began.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When the next status began. Empty while it lasts: nothing came after it before the data ends.

### dim_payment

One payment from a customer: a bank transfer, a card payment or a check. It may cover several bills: `fact_payment_application` says how much went to which.

- `payment_id` (BIGINT): The payment's number.
- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `method` (VARCHAR): How it was paid, as in `dim_account.pays_by`.
  - `bank_transfer`: From its bank.
  - `card`: By card.
  - `check`: A check in the mail.
- `amount_cents` (BIGINT): What was paid, in cents. [cents]
- `received_at` (TIMESTAMP): When it came in.
- `received_date_key` (INTEGER, joins `dim_date.date_key`): The day of `received_at`, as `yyyymmdd`.
- `posted_at` (TIMESTAMP): When the payment processor posted it and the books changed; empty until then.
- `posted_date_key` (INTEGER, joins `dim_date.date_key`): The day of `posted_at`, as `yyyymmdd`.

### fact_payment_application

How much of one payment went to one bill. A payment may cover several bills, and a bill may take two payments.

- `payment_id` (BIGINT, joins `dim_payment.payment_id`): Which `dim_payment` this row belongs to; NULL when there is none in that table.
- `invoice_id` (VARCHAR, joins `dim_invoice.invoice_id`): Which `dim_invoice` this row belongs to; NULL when there is none in that table.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer who paid.
- `amount_applied_cents` (BIGINT): How much of the payment went to the bill, in cents. [cents]

### fact_credit_note

Money taken off a bill, because goods came back or because support took the delivery charge off.

- `credit_note_id` (BIGINT): The credit note's number.
- `invoice_id` (VARCHAR, joins `dim_invoice.invoice_id`): Which `dim_invoice` this row belongs to; NULL when there is none in that table.
- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `order_id` (VARCHAR, joins `dim_order.order_id`): The order the bill was for.
- `case_id` (VARCHAR, joins `dim_support_case.case_id`): The support case in which a delivery charge was taken off; empty on a return, whose case is on `fact_return`.
- `reason` (VARCHAR): What the customer said was wrong.
  - `wrong_product`: Another product altogether.
  - `wrong_size`: The right product in another size.
  - `wrong_pack`: The right product in another pack.
  - `delivery_charge`: A delivery charge the customer should not have paid.
- `amount_cents` (BIGINT): How much, in cents: what the returned line came to, or the delivery charge. [cents]
- `issued_at` (TIMESTAMP): When it was written.
- `issued_date_key` (INTEGER, joins `dim_date.date_key`): The day of `issued_at`, as `yyyymmdd`.

### fact_statement

What a customer owed on one billing day, sent once a month on its own day of the month.

- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `period_from` (TIMESTAMP): When the statement before it was cut.
- `sent_at` (TIMESTAMP): When it was cut and emailed; it covers everything on the books until then.
- `sent_date_key` (INTEGER, joins `dim_date.date_key`): The day of `sent_at`, as `yyyymmdd`.
- `closing_balance_cents` (BIGINT): What the customer owed at that moment, in cents, due or not. [cents]
- `conversation_id` (BIGINT, joins `dim_conversation.conversation_id`): The email it went out in.

### fact_reminder

One reminder about one bill: a first, a second, and then a final demand.

- `invoice_id` (VARCHAR, joins `dim_invoice.invoice_id`): Which `dim_invoice` this row belongs to; NULL when there is none in that table.
- `level` (BIGINT): 1 for a first reminder, 2 for a second, 3 for the final demand.
- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `amount_due_cents` (BIGINT): What the books said was owed on the bill when it was sent, in cents. [cents]
- `sent_at` (TIMESTAMP): When it was sent: always during a reminder run of the finance calendar.
- `sent_date_key` (INTEGER, joins `dim_date.date_key`): The day of `sent_at`, as `yyyymmdd`.
- `conversation_id` (BIGINT, joins `dim_conversation.conversation_id`): The email chain it is in: one a bill.

### fact_account_standing

One stretch of time in which a customer stood with Cascade in one way: trading, overdue, on credit hold, closed.

- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `status` (VARCHAR): How the customer stood.
  - `onboarding`: The account is being opened, or copied from the old books.
  - `trading`: Nothing it owes is past due.
  - `payment_overdue`: A bill is past its due date, but none is as old as the credit policy allows; orders go on.
  - `on_credit_hold`: A bill is as old as the credit policy allows: new orders wait until it is paid.
  - `back_in_order`: It has paid what was overdue, or what kept it on hold; the credit desk is putting that on file. Orders go on.
  - `leaving`: The customer has had enough of Cascade and buys elsewhere: it orders nothing more, and what it has ordered is delivered and paid for.
  - `closing_the_account`: Nothing is owed on its orders; the credit desk is closing the account.
  - `winding_up`: The customer has no money; the credit desk waits to hear what becomes of the business. It pays nothing and orders nothing.
  - `account_closed`: The account is closed, and anything it still owed is written off.
- `began_at` (TIMESTAMP): When this status began.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When the next status began. Empty while it lasts: nothing came after it before the data ends.

### dim_support_case

One thing a customer turned to support about, about an order or about a machine, as it stands at the end of the data. `fact_case_status` has every status it went through and `fact_case_event` what was done on it.

- `case_id` (VARCHAR): The case number, CS- and six digits.
- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `contact_id` (BIGINT, joins `dim_contact.contact_id`): The person at the customer who raised it.
- `opened_at` (TIMESTAMP): When it reached support.
- `opened_date_key` (INTEGER, joins `dim_date.date_key`): The day of `opened_at`, as `yyyymmdd`.
- `category` (VARCHAR): What kind of problem it is.
  - `late_or_lost`: A box nobody was there to take, or that does not come.
  - `wrong_item`: Something in the box is not what was ordered.
  - `billing`: Something on a bill the customer does not understand.
  - `fault`: A machine has stopped or runs badly.
- `channel` (VARCHAR): How it reached support. Who called is called back.
  - `phone`: A call, or a message on the answering machine when nobody is there.
  - `web_form`: The form on the website.
  - `email`: An email.
- `priority` (VARCHAR): How urgent it is, given when the ticket is first read; normal until then. The support policy has a target for each.
  - `low`: Can wait: a small customer's question about a bill.
  - `normal`: In its turn.
  - `priority`: First: a key account's, or a machine a café cannot do without that has stopped.
- `order_id` (VARCHAR, joins `dim_order.order_id`): The order it is about; empty when it is about a machine.
- `shipment_number` (BIGINT): The box of that order it is about; empty when it is not about a delivery.
- `equipment_id` (BIGINT, joins `dim_equipment.equipment_id`): The machine it is about; empty when it is about an order.
- `reported_condition` (VARCHAR): What the customer says of the machine: down or degraded. Empty when it is not about one.
  - `down`: It does not work at all.
  - `degraded`: It works, but not as it should.
- `pod` (VARCHAR): Which pod of the support desk deals with it, as in `dim_employee.work_queue`.
  - `support_pod_a`: Whatever is about an order.
  - `support_pod_b`: Machines.
- `assigned_agent_id` (VARCHAR, joins `dim_employee.employee_id`): Whose case it is: the agent the ticket system dealt it to, and then whoever took it up last.
- `work_order_id` (BIGINT, joins `dim_work_order.work_order_id`): The technician's job it led to, the latest if there were several; empty while there is none.
- `technician_id` (VARCHAR, joins `dim_employee.employee_id`): The technician who did that job; empty until the job is done.
- `on_call_technician_id` (VARCHAR, joins `dim_employee.employee_id`): The technician who rang the customer back because nobody of the pod was in; empty on every other case.
- `conversation_id` (BIGINT, joins `dim_conversation.conversation_id`): The conversation it is dealt with in.
- `delivery_charge_taken_off` (BOOLEAN): Whether support agreed to take the delivery charge off the bill.
- `status` (VARCHAR): Where the case stands now.
  - `case_opened`: The ticket is in and dealt to an agent, with a copy to somebody whose work it is about. It is read and sorted in support's hours.
  - `nobody_at_the_desk`: A machine that cannot wait has stopped while nobody who deals with machines is at the support desk; the call goes to whoever answers first, a technician at work or on call, or the desk.
  - `trying_who_is_on_call`: The call is being put through.
  - `technician_rings_back`: A technician at work, or the one on call, has the customer on the line.
  - `waiting_for_agent`: Waiting until its agent, or anybody of the pod once it is for anyone, is at work and free.
  - `lost_patience`: The customer has waited too long and is writing again.
  - `agent_working`: An agent has taken it up and is looking into it: the pick list, the carrier, the bill, what the machine does and does not do.
  - `on_the_phone`: The agent has the customer on the line.
  - `cut_off`: The agent fell ill in the middle of the call and has put the receiver down. No case in these records came to this.
  - `waiting_on_customer`: Support has asked the customer something; no agent has it in hand.
  - `escalated_to_senior`: Being passed to the senior desk, with a note of what has been tried.
  - `waiting_for_senior`: Waiting until a senior agent is at work and free.
  - `senior_working`: A senior agent is putting it right.
  - `dispatch_requested`: A technician has to go and look; the job is with the dispatch desk, and a dispatcher is in the ticket.
  - `technician_overdue`: The machine is still not put right, and the customer has asked after the technician.
  - `technician_is_done`: The technician has done the job and is telling the customer so.
  - `resolved`: The customer has been told it is settled, and may still say otherwise.
  - `reopened`: The customer says it is not settled; back to the pod.
  - `customer_gave_up`: The customer stopped asking before it was settled, or never answered.
  - `closed`: Settled, and nothing more was heard.

### fact_case_event

One thing done on a support case: the first response, a reply, its passing to a senior, its settling. A case nobody has got to yet, or that the customer gave up on, may have none.

- `case_id` (VARCHAR, joins `dim_support_case.case_id`): Which `dim_support_case` this row belongs to; NULL when there is none in that table.
- `done_at` (TIMESTAMP): When.
- `done_date_key` (INTEGER, joins `dim_date.date_key`): The day of `done_at`, as `yyyymmdd`.
- `event` (VARCHAR): What was done.
  - `first_response`: Somebody in support has taken it up and written to the customer.
  - `reply`: Support has written or talked to the customer again.
  - `escalation`: It was passed to the senior desk.
  - `resolution`: The customer was told it was settled: by support, or by the technician who settled it.
- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): Who did it; on an escalation, whose case it was.
- `conversation_id` (BIGINT, joins `dim_conversation.conversation_id`): Where it was done: on the ticket, or on a call.

### fact_case_status

One status of one support case, from its beginning to its end.

- `case_id` (VARCHAR, joins `dim_support_case.case_id`): Which `dim_support_case` this row belongs to; NULL when there is none in that table.
- `status` (VARCHAR): The status.
  - `case_opened`: The ticket is in and dealt to an agent, with a copy to somebody whose work it is about. It is read and sorted in support's hours.
  - `nobody_at_the_desk`: A machine that cannot wait has stopped while nobody who deals with machines is at the support desk; the call goes to whoever answers first, a technician at work or on call, or the desk.
  - `trying_who_is_on_call`: The call is being put through.
  - `technician_rings_back`: A technician at work, or the one on call, has the customer on the line.
  - `waiting_for_agent`: Waiting until its agent, or anybody of the pod once it is for anyone, is at work and free.
  - `lost_patience`: The customer has waited too long and is writing again.
  - `agent_working`: An agent has taken it up and is looking into it: the pick list, the carrier, the bill, what the machine does and does not do.
  - `on_the_phone`: The agent has the customer on the line.
  - `cut_off`: The agent fell ill in the middle of the call and has put the receiver down. No case in these records came to this.
  - `waiting_on_customer`: Support has asked the customer something; no agent has it in hand.
  - `escalated_to_senior`: Being passed to the senior desk, with a note of what has been tried.
  - `waiting_for_senior`: Waiting until a senior agent is at work and free.
  - `senior_working`: A senior agent is putting it right.
  - `dispatch_requested`: A technician has to go and look; the job is with the dispatch desk, and a dispatcher is in the ticket.
  - `technician_overdue`: The machine is still not put right, and the customer has asked after the technician.
  - `technician_is_done`: The technician has done the job and is telling the customer so.
  - `resolved`: The customer has been told it is settled, and may still say otherwise.
  - `reopened`: The customer says it is not settled; back to the pod.
  - `customer_gave_up`: The customer stopped asking before it was settled, or never answered.
  - `closed`: Settled, and nothing more was heard.
- `began_at` (TIMESTAMP): When this status began.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When the next status began. Empty while it lasts: nothing came after it before the data ends.

### fact_case_assignment

One stretch in which one person had one support case in hand. It ends as they settle the case, send it back to the customer with a question, or go home; so a case has as many rows as times it was taken up, by one person or several. Jobs and orders people had in hand are in `fact_job_assignment` and `fact_warehouse_task`.

- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): Which `dim_employee` this row belongs to; NULL when there is none in that table.
- `case_id` (VARCHAR, joins `dim_support_case.case_id`): Which `dim_support_case` this row belongs to; NULL when there is none in that table.
- `desk` (VARCHAR): Whether it was taken up at the agents' desk or at the seniors'.
- `began_at` (TIMESTAMP): When they took it up.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When they let it go.

### dim_conversation

One conversation and the place it happens: a team's standing chat channel, a chain of emails, a support ticket, a phone call, a word on the radio, or colleagues talking about something wrong outside.

- `conversation_id` (BIGINT): The conversation's number.
- `kind` (VARCHAR): What sort of conversation it is.
  - `team_channel`: A team's standing chat channel.
  - `email`: A chain of emails with a customer.
  - `ticket`: The messages about one support case.
  - `phone_call`: One call between a support agent and a customer.
  - `radio`: A technician on the road and the dispatch desk.
  - `incident`: Colleagues keeping each other posted while something outside Cascade is wrong.
- `name` (VARCHAR): What the conversation is called: the business it is with, or what is wrong outside.
- `subject` (VARCHAR): What it is about.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer it is with, or on the radio the one a technician is going to; empty on other conversations among colleagues and on a quote to a business that was not a customer yet.
- `contact_id` (BIGINT, joins `dim_contact.contact_id`): The person at the customer it is with; empty when it is among colleagues.
- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): The colleague in whose name Cascade writes, whether they are at work that day or not; on a call the agent who rang, on the radio the technician, on an incident the senior who keeps the others posted. Empty on a team's channel and on a ticket, which may pass through several hands.
- `case_id` (VARCHAR, joins `dim_support_case.case_id`): The support case it is about; empty on every other conversation.
- `work_order_id` (BIGINT, joins `dim_work_order.work_order_id`): The technician's job it is about; empty on every other conversation.
- `invoice_id` (VARCHAR, joins `dim_invoice.invoice_id`): The bill it reminds the customer of; empty on every other conversation.
- `quote_id` (BIGINT, joins `dim_quote.quote_id`): The quote it carries; empty on every other conversation.
- `opened_at` (TIMESTAMP): When the conversation began.
- `closed_at` (TIMESTAMP): When it ended; empty while it is open.

### dim_equipment

One machine with its own serial number at a customer's site, in use or still in its crate, as it stands at the end of the data.

- `equipment_id` (BIGINT): The machine's number in these books.
- `serial_number` (VARCHAR): The serial number on the machine's plate: the maker's lot, then a running number.
- `product_id` (BIGINT, joins `dim_product.product_id`): The model.
- `lot` (VARCHAR): The maker's lot it came from, stamped on its plate as year, month and line.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer who owns it.
- `site_id` (BIGINT, joins `dim_place.place_id`): The customer's site it is at.
- `order_id` (VARCHAR, joins `dim_order.order_id`): The order that sold it; empty on machines that stood there before 2025-10-01.
- `line_number` (BIGINT): The line of that order.
- `installed_at` (TIMESTAMP): When it was installed. The day it was delivered, while it still waits to be installed.
- `condition` (VARCHAR): How it is. Empty while it is in its crate.
  - `working`: It works as it should.
  - `degraded`: It works, but not as it should.
  - `down`: It does not work.
- `status` (VARCHAR): Where the machine is in its life now.
  - `install_booked`: Delivered and still in its crate, waiting for a technician.
  - `in_service`: Working, every day.
  - `out_of_service`: Not working; the customer has told support.
  - `running_poorly`: Still in use, but not as it should be; the customer has told support.
  - `with_another_firm`: The customer gave up on support and has somebody else look at it.
  - `back_in_use`: Just put right, and being tried out.
  - `retired`: Not worth mending, and taken out.
  - `customer_has_left`: Its owner no longer buys from Cascade, which hears nothing more of it.
- `retired_at` (TIMESTAMP): When it was taken out for good; empty while it is in use.
- `service_plan_id` (BIGINT, joins `dim_service_plan.service_plan_id`): The latest service plan on it, in force or run out; empty when there never was one.

### fact_equipment_status

One status of one machine, from its beginning to its end: working, running poorly, out of service.

- `equipment_id` (BIGINT, joins `dim_equipment.equipment_id`): Which `dim_equipment` this row belongs to; NULL when there is none in that table.
- `status` (VARCHAR): The status.
  - `install_booked`: Delivered and still in its crate, waiting for a technician.
  - `in_service`: Working, every day.
  - `out_of_service`: Not working; the customer has told support.
  - `running_poorly`: Still in use, but not as it should be; the customer has told support.
  - `with_another_firm`: The customer gave up on support and has somebody else look at it.
  - `back_in_use`: Just put right, and being tried out.
  - `retired`: Not worth mending, and taken out.
  - `customer_has_left`: Its owner no longer buys from Cascade, which hears nothing more of it.
- `began_at` (TIMESTAMP): When this status began.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When the next status began. Empty while it lasts: nothing came after it before the data ends.

### dim_service_plan

A service plan a customer took out on one machine. A new plan is sold on an order and billed with it; there is no bill for its renewal.

- `service_plan_id` (BIGINT): The contract's number.
- `product_id` (BIGINT, joins `dim_product.product_id`): The plan bought.
- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `equipment_id` (BIGINT, joins `dim_equipment.equipment_id`): The machine it covers; empty while the customer has none of that kind without a plan.
- `order_id` (VARCHAR, joins `dim_order.order_id`): The order that sold it; empty on a plan from before 2025-10-01.
- `started_at` (TIMESTAMP): When cover began. It comes up for renewal on the same day of the year.
- `status` (VARCHAR): Whether it is in force now.
  - `signed`: The customer has signed.
  - `finding_the_machine`: The sales floor is noting which of the customer's machines it is for.
  - `nothing_to_cover`: The customer has no machine of that kind without a plan; the plan waits until it has. No plan in these records came to this.
  - `in_force`: The machine is covered.
  - `up_for_renewal`: The year is over; the machine stays covered until the customer has answered. These books hold no bill for another year.
  - `run_out`: The machine is no longer covered.

### dim_work_order

One job for a technician at a customer's site: putting in a machine, mending one, or its yearly check, as it stands at the end of the data. There is no bill for a job.

- `work_order_id` (BIGINT): The job's number.
- `job_type` (VARCHAR): What sort of job it is.
  - `install`: A new machine is unpacked, connected and tried out.
  - `repair`: A machine that failed or runs badly is put right.
  - `maintenance`: The yearly check.
- `priority` (VARCHAR): How urgent it is. The dispatch policy says how soon a technician is promised for each.
  - `low`: Can wait a few days.
  - `normal`: In its turn.
  - `priority`: First: as urgent as the case it came from.
- `equipment_id` (BIGINT, joins `dim_equipment.equipment_id`): Which `dim_equipment` this row belongs to; NULL when there is none in that table.
- `account_id` (VARCHAR, joins `dim_account.account_id`): Which `dim_account` this row belongs to; NULL when there is none in that table.
- `case_id` (VARCHAR, joins `dim_support_case.case_id`): The support case that asked for it; empty on an install or a yearly check.
- `logged_at` (TIMESTAMP): When the job was written up.
- `logged_date_key` (INTEGER, joins `dim_date.date_key`): The day of `logged_at`, as `yyyymmdd`.
- `promised_by` (TIMESTAMP): When the customer was told a technician would be there at the latest. It moves when a missing part comes in, so this is the last promise.
- `asks_team` (VARCHAR): The technicians who are asked to do it, as in `dim_employee.work_queue`: those of the machine's own territory, or of the next one when they cannot get to it in time. Values: `front_office`, `sales_metro`, `sales_valley`, `sales_coast_gorge`, `sales_central_south`, `dispatch_desk`, `ar_desk`, `credit_desk`, `payroll_desk`, `people_desk`, `support_senior`, `support_pod_a`, `support_pod_b`, `field_metro`, `field_valley`, `field_coast_gorge`, `field_central_south`, `warehouse_receiving`, `warehouse_pick`, `warehouse_pack`, `warehouse_shipping`.
- `technician_id` (VARCHAR, joins `dim_employee.employee_id`): The technician who has it, or had it last; empty until one gets it.
- `dispatcher_id` (VARCHAR, joins `dim_employee.employee_id`): The dispatcher the technician last talked to on the radio; empty when nobody was on the desk, and until a technician sets out.
- `needs_product_id` (BIGINT, joins `dim_product.product_id`): The part that was not on the truck and had to be ordered for a second visit; empty when there was none.
- `finished_at` (TIMESTAMP): When the work at the customer's was done; empty until then.
- `finished_date_key` (INTEGER, joins `dim_date.date_key`): The day of `finished_at`, as `yyyymmdd`.
- `status` (VARCHAR): Where the job stands now.
  - `job_logged`: The dispatch desk is writing it up: what, where, and by when somebody is promised.
  - `on_the_list`: On the dispatch desk's list, not yet with anybody; the technicians are given the day's jobs in the morning, and those over the mountains on Tuesdays and Thursdays.
  - `put_down_for_saturday`: On the round of whoever is on call on Saturday.
  - `asking_next_territory`: Its own technicians could not get to it in time, so the dispatch desk is ringing round those of the next territory.
  - `awaiting_dispatch`: Given out; it waits until a technician of its own territory, or of the next one if that was asked, is at work and free.
  - `technician_assigned`: A technician has it and is picking up the keys of their truck.
  - `loading_truck`: The technician is loading tools and parts in the yard.
  - `at_the_gate`: Ready to set off and picking up the radio; while the desk is talking to another truck it waits.
  - `on_the_radio`: On the road and telling the dispatch desk where they are going.
  - `truck_en_route`: The truck is on its way to the customer.
  - `technician_on_site`: The technician is at the machine.
  - `parts_needed`: A part is missing; the technician is packing up and noting down which.
  - `part_to_be_ordered`: Back in the truck, and picking up the radio about the part.
  - `asking_for_the_part`: On the radio, asking the dispatch desk to order the part.
  - `work_done`: The work is done and the customer has signed for it; the technician is packing up.
  - `beyond_repair`: The machine is not worth mending; the technician is telling the customer so and disconnecting it.
  - `visit_cut_short`: The technician has fallen ill at the customer's.
  - `sent_home_ill`: The technician has fallen ill on the way.
  - `truck_left_behind`: The technician is at home, ill, and a colleague is fetching the truck.
  - `driving_back`: The truck is on its way back to the yard.
  - `back_in_the_yard`: The truck is in the yard; the technician is unloading and handing in the paperwork.
  - `awaiting_parts`: Waiting for the part to come in.
  - `return_visit_booked`: The part is in, and the customer is told that somebody is coming back.
  - `job_closed`: Done, and the truck is back.
  - `called_off`: A yearly check nobody had set out for when the machine was taken out or its owner left, on the list or given out.

### fact_work_order_status

One status of one job, from its beginning to its end.

- `work_order_id` (BIGINT, joins `dim_work_order.work_order_id`): Which `dim_work_order` this row belongs to; NULL when there is none in that table.
- `status` (VARCHAR): The status.
  - `job_logged`: The dispatch desk is writing it up: what, where, and by when somebody is promised.
  - `on_the_list`: On the dispatch desk's list, not yet with anybody; the technicians are given the day's jobs in the morning, and those over the mountains on Tuesdays and Thursdays.
  - `put_down_for_saturday`: On the round of whoever is on call on Saturday.
  - `asking_next_territory`: Its own technicians could not get to it in time, so the dispatch desk is ringing round those of the next territory.
  - `awaiting_dispatch`: Given out; it waits until a technician of its own territory, or of the next one if that was asked, is at work and free.
  - `technician_assigned`: A technician has it and is picking up the keys of their truck.
  - `loading_truck`: The technician is loading tools and parts in the yard.
  - `at_the_gate`: Ready to set off and picking up the radio; while the desk is talking to another truck it waits.
  - `on_the_radio`: On the road and telling the dispatch desk where they are going.
  - `truck_en_route`: The truck is on its way to the customer.
  - `technician_on_site`: The technician is at the machine.
  - `parts_needed`: A part is missing; the technician is packing up and noting down which.
  - `part_to_be_ordered`: Back in the truck, and picking up the radio about the part.
  - `asking_for_the_part`: On the radio, asking the dispatch desk to order the part.
  - `work_done`: The work is done and the customer has signed for it; the technician is packing up.
  - `beyond_repair`: The machine is not worth mending; the technician is telling the customer so and disconnecting it.
  - `visit_cut_short`: The technician has fallen ill at the customer's.
  - `sent_home_ill`: The technician has fallen ill on the way.
  - `truck_left_behind`: The technician is at home, ill, and a colleague is fetching the truck.
  - `driving_back`: The truck is on its way back to the yard.
  - `back_in_the_yard`: The truck is in the yard; the technician is unloading and handing in the paperwork.
  - `awaiting_parts`: Waiting for the part to come in.
  - `return_visit_booked`: The part is in, and the customer is told that somebody is coming back.
  - `job_closed`: Done, and the truck is back.
  - `called_off`: A yearly check nobody had set out for when the machine was taken out or its owner left, on the list or given out.
- `began_at` (TIMESTAMP): When this status began.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When the next status began. Empty while it lasts: nothing came after it before the data ends.

### fact_visit

One call of a technician at a customer's site. Most jobs take one; a job that lacked a part, or was cut short, takes another.

- `work_order_id` (BIGINT, joins `dim_work_order.work_order_id`): Which `dim_work_order` this row belongs to; NULL when there is none in that table.
- `visit_number` (BIGINT): Its place among the job's visits, from 1.
- `equipment_id` (BIGINT, joins `dim_equipment.equipment_id`): The machine.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer.
- `technician_id` (VARCHAR, joins `dim_employee.employee_id`): Who went.
- `truck_id` (BIGINT, joins `dim_truck.truck_id`): The truck they went in.
- `arrived_at` (TIMESTAMP): When they got there.
- `arrived_date_key` (INTEGER, joins `dim_date.date_key`): The day of `arrived_at`, as `yyyymmdd`.
- `left_at` (TIMESTAMP): When they were done at the site.
- `outcome` (VARCHAR): How it ended.
  - `done`: The job was finished.
  - `part_needed`: A part was not on the truck; somebody has to come back with it.
  - `beyond_repair`: The machine is not worth mending.
  - `cut_short`: The technician fell ill and went home.

### fact_part_used

One kind of part a technician fitted on a job, and how many of it: the bridge between jobs and products. There is no bill for it.

- `work_order_id` (BIGINT, joins `dim_work_order.work_order_id`): Which `dim_work_order` this row belongs to; NULL when there is none in that table.
- `product_id` (BIGINT, joins `dim_product.product_id`): The part.
- `quantity` (BIGINT): How many of it.
- `fitted_at` (TIMESTAMP): When it was written down.
- `fitted_date_key` (INTEGER, joins `dim_date.date_key`): The day of `fitted_at`, as `yyyymmdd`.

### fact_job_assignment

One stretch in which one technician had one job in hand, from taking it to being back in the yard. Only jobs: cases and orders in hand have tables of their own.

- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): Which `dim_employee` this row belongs to; NULL when there is none in that table.
- `work_order_id` (BIGINT, joins `dim_work_order.work_order_id`): Which `dim_work_order` this row belongs to; NULL when there is none in that table.
- `began_at` (TIMESTAMP): When they took it.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When they were free again.

### dim_truck

One service truck, driven by one technician.

- `truck_id` (BIGINT): The truck's number in these books.
- `name` (VARCHAR): The number on its door.
- `technician_id` (VARCHAR, joins `dim_employee.employee_id`): The technician it is assigned to now.
- `based_at_id` (BIGINT, joins `dim_place.place_id`): The yard it stands in when it is not out.

### dim_place

Somewhere a person or a thing can be: a building, a room, a bench, a truck, a customer's site or a counter in it.

- `place_id` (BIGINT): The place's number.
- `name` (VARCHAR): What people call the place.
- `kind` (VARCHAR): What sort of place it is.
  - `campus`: Cascade's headquarters in Portland.
  - `depot`: A depot: Cascade's own in Bend, or the parcel carrier's.
  - `office_area`: A group of rooms or desks.
  - `room`: A room.
  - `desk`: A desk or a group of them.
  - `warehouse`: The warehouse as a whole.
  - `workshop`: The repair workshop.
  - `dock`: A loading dock.
  - `storage`: Racks, shelves or a cage.
  - `bench`: A packing or repair bench.
  - `yard`: Where trucks are parked.
  - `truck`: A service truck.
  - `van`: A delivery van.
  - `road`: The roads to the customers of a city.
  - `site`: A customer's premises.
  - `counter`: A customer's counter.
  - `back_room`: A customer's back room.
  - `office`: A customer's office.
- `city_id` (BIGINT, joins `dim_city.city_id`): Which `dim_city` this row belongs to; NULL when there is none in that table.
- `inside_place_id` (BIGINT, joins `dim_place.place_id`): The place it is in now: a key to this same table. Empty on a place that stands on its own.
- `account_id` (VARCHAR, joins `dim_account.account_id`): The customer whose place it is; empty on Cascade's own, the carrier's and the roads, and on a business's that is not a customer.
- `operator` (VARCHAR): Who runs it: Cascade, the parcel carrier, a customer or a business sales has talked to, by name; Nobody on the road.
- `street_address` (VARCHAR): Its street address; empty on a place inside another.

### fact_warehouse_task

One order in the hands of one picker or one packer, from taking it up to letting it go. A box that is packed twice, or an order in two boxes, has more than one of each. Only orders: cases and jobs in hand have tables of their own.

- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): Which `dim_employee` this row belongs to; NULL when there is none in that table.
- `order_id` (VARCHAR, joins `dim_order.order_id`): Which `dim_order` this row belongs to; NULL when there is none in that table.
- `task` (VARCHAR): pick or pack.
- `began_at` (TIMESTAMP): When they took it up.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When they were done with it.

### fact_absence

One spell of sickness or leave.

- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): Who was away.
- `kind` (VARCHAR): Sickness or leave.
  - `sickness`: Ill.
  - `leave`: On holiday.
- `began_at` (TIMESTAMP): When it began.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When they were fit or back again; empty while they are away.

### fact_shift_cover

One shift whose own person was away: who should have worked it and who stood in, if anyone did.

- `absent_employee_id` (VARCHAR, joins `dim_employee.employee_id`): Whose shift it was.
- `shift_began_at` (TIMESTAMP): When the shift was to begin.
- `shift_date_key` (INTEGER, joins `dim_date.date_key`): The day of `shift_began_at`, as `yyyymmdd`.
- `shift_ends_at` (TIMESTAMP): When the shift was to end.
- `shift_line` (VARCHAR): The seat on the roster. The shift is the one of `fact_shift` that starts at shift_began_at and whose `dim_shift_pattern.name` is the seat, with _evenings, _weekend or _saturday after it for those shifts. Values: `front_office_1`, `front_office_2`, `front_office_3`, `front_office_4`, `sales_metro_1`, `sales_metro_2`, `sales_metro_3`, `sales_valley_1`, `sales_valley_2`, `sales_coast_gorge_1`, `sales_coast_gorge_2`, `sales_central_south_1`, `sales_central_south_2`, `sales_central_south_3`, `dispatch_desk_1`, `dispatch_desk_2`, `ar_desk_1`, `ar_desk_2`, `ar_desk_3`, `credit_desk_1`, `payroll_desk_1`, `people_desk_1`, `people_desk_2`, `support_senior_1`, `support_senior_2`, `support_pod_a_1`, `support_pod_a_2`, `support_pod_a_3`, `support_pod_a_4`, `support_pod_b_1`, `support_pod_b_2`, `support_pod_b_3`, `field_metro_1`, `field_metro_2`, `field_metro_3`, `field_metro_4`, `field_valley_1`, `field_valley_2`, `field_valley_3`, `field_coast_gorge_1`, `field_coast_gorge_2`, `field_central_south_1`, `field_central_south_2`, `field_central_south_3`, `warehouse_receiving_1`, `warehouse_receiving_2`, `warehouse_receiving_3`, `warehouse_pick_1`, `warehouse_pick_2`, `warehouse_pick_3`, `warehouse_pick_4`, `warehouse_pick_5`, `warehouse_pick_6`, `warehouse_pick_7`, `warehouse_pack_1`, `warehouse_pack_2`, `warehouse_pack_3`, `warehouse_pack_4`, `warehouse_shipping_1`, `warehouse_shipping_2`.
- `outcome` (VARCHAR): Whether the shift was covered.
  - `covered`: A colleague came in.
  - `nobody_free`: No colleague was free.
  - `went_home_ill`: They fell ill at work and nobody took over.
- `stand_in_employee_id` (VARCHAR, joins `dim_employee.employee_id`): Who came in; empty when nobody did.

### fact_overtime

One time somebody worked on after their own shift.

- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): Who worked on.
- `began_at` (TIMESTAMP): When their own shift was over.
- `began_date_key` (INTEGER, joins `dim_date.date_key`): The day of `began_at`, as `yyyymmdd`.
- `ended_at` (TIMESTAMP): When they were done; empty until then.
- `hours_paid` (BIGINT): How many hours are paid for it: every hour begun counts. [hours]
- `reason` (VARCHAR): Why they worked on.
  - `too_much_waiting`: Too many orders were still waiting for a picker or a packer.
  - `finishing_a_job`: A technician was still out on a job.

### fact_payslip

One person's pay for one two-week pay period.

- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): Whose pay it is.
- `paid_at` (TIMESTAMP): When it was paid.
- `paid_date_key` (INTEGER, joins `dim_date.date_key`): The day of `paid_at`, as `yyyymmdd`.
- `base_pay_cents` (BIGINT): Ordinary pay for the period, in cents. [cents]
- `stand_in_pay_cents` (BIGINT): Extra for shifts worked in a colleague's place, in cents, at a flat rate a shift. [cents]
- `overtime_pay_cents` (BIGINT): Extra for overtime, in cents, at a flat rate for every hour begun. [cents]

### fact_vacancy

A vacancy a departure opened, from the day the seat fell empty to the new person's first day.

- `vacancy_id` (BIGINT): The vacancy's number.
- `vacated_by_employee_id` (VARCHAR, joins `dim_employee.employee_id`): Whose seat it was.
- `filled_by_employee_id` (VARCHAR, joins `dim_employee.employee_id`): Who got the job; empty until their first day.
- `job_title` (VARCHAR): The job title.
- `department` (VARCHAR): The department's name.
- `territory_id` (BIGINT, joins `dim_territory.territory_id`): Which `dim_territory` this row belongs to; NULL when there is none in that table.
- `shift_line` (VARCHAR): The seat on the roster that is empty. Values: `front_office_1`, `front_office_2`, `front_office_3`, `front_office_4`, `sales_metro_1`, `sales_metro_2`, `sales_metro_3`, `sales_valley_1`, `sales_valley_2`, `sales_coast_gorge_1`, `sales_coast_gorge_2`, `sales_central_south_1`, `sales_central_south_2`, `sales_central_south_3`, `dispatch_desk_1`, `dispatch_desk_2`, `ar_desk_1`, `ar_desk_2`, `ar_desk_3`, `credit_desk_1`, `payroll_desk_1`, `people_desk_1`, `people_desk_2`, `support_senior_1`, `support_senior_2`, `support_pod_a_1`, `support_pod_a_2`, `support_pod_a_3`, `support_pod_a_4`, `support_pod_b_1`, `support_pod_b_2`, `support_pod_b_3`, `field_metro_1`, `field_metro_2`, `field_metro_3`, `field_metro_4`, `field_valley_1`, `field_valley_2`, `field_valley_3`, `field_coast_gorge_1`, `field_coast_gorge_2`, `field_central_south_1`, `field_central_south_2`, `field_central_south_3`, `warehouse_receiving_1`, `warehouse_receiving_2`, `warehouse_receiving_3`, `warehouse_pick_1`, `warehouse_pick_2`, `warehouse_pick_3`, `warehouse_pick_4`, `warehouse_pick_5`, `warehouse_pick_6`, `warehouse_pick_7`, `warehouse_pack_1`, `warehouse_pack_2`, `warehouse_pack_3`, `warehouse_pack_4`, `warehouse_shipping_1`, `warehouse_shipping_2`.
- `reason` (VARCHAR): Why the last person left.
  - `better_offer`: They were offered a better job.
  - `worn_out`: They had had enough of the work.
  - `dismissed`: Cascade let them go. Nobody in these records was.
- `opened_at` (TIMESTAMP): When it was opened.
- `opened_date_key` (INTEGER, joins `dim_date.date_key`): The day of `opened_at`, as `yyyymmdd`.
- `status` (VARCHAR): How far the hiring has come.
  - `opened`: The people team is going through the letters on file and has a first choice.
  - `interviewing`: Talking to the applicant.
  - `offer_made`: The offer is with the applicant.
  - `back_to_the_file`: The applicant said no; the next one is being rung.
  - `first_day`: The new person walks in; a technician is given the keys of the truck left behind.
  - `filled`: The seat is taken again.

### dim_shift_pattern

One seat on the roster and the kind of shift it works: weekday shifts, Saturdays, evenings or weekends on call. A roster that was drawn up anew has a row for each version, under the same name. The finance calendar's runs are not seats, and are left out.

- `shift_pattern_id` (BIGINT): The pattern's number.
- `name` (VARCHAR): The seat, as in `dim_employee.shift_line`, with _evenings, _weekend or _saturday after it for those shifts. Not unique: a seat has one row in each version of its roster. Values: `field_metro_1`, `field_metro_2`, `field_metro_3`, `field_metro_4`, `field_valley_1`, `field_valley_2`, `field_valley_3`, `field_coast_gorge_1`, `field_coast_gorge_2`, `field_central_south_1`, `field_central_south_2`, `field_central_south_3`, `field_metro_1_evenings`, `field_metro_1_weekend`, `field_metro_2_evenings`, `field_metro_2_weekend`, `field_metro_3_evenings`, `field_metro_3_weekend`, `field_metro_4_evenings`, `field_metro_4_weekend`, `field_valley_1_evenings`, `field_valley_1_weekend`, `field_valley_2_evenings`, `field_valley_2_weekend`, `field_valley_3_evenings`, `field_valley_3_weekend`, `field_coast_gorge_1_evenings`, `field_coast_gorge_1_weekend`, `field_coast_gorge_2_evenings`, `field_coast_gorge_2_weekend`, `field_central_south_1_evenings`, `field_central_south_1_weekend`, `field_central_south_2_evenings`, `field_central_south_2_weekend`, `field_central_south_3_evenings`, `field_central_south_3_weekend`, `support_senior_1`, `support_senior_2`, `support_pod_a_1`, `support_pod_a_2`, `support_pod_a_3`, `support_pod_a_4`, `support_pod_b_1`, `support_pod_b_2`, `support_pod_b_3`, `warehouse_receiving_1`, `warehouse_receiving_2`, `warehouse_receiving_3`, `warehouse_receiving_3_saturday`, `warehouse_pick_1`, `warehouse_pick_2`, `warehouse_pick_3`, `warehouse_pick_4`, `warehouse_pick_5`, `warehouse_pick_6`, `warehouse_pick_6_saturday`, `warehouse_pick_7`, `warehouse_pick_7_saturday`, `warehouse_pack_1`, `warehouse_pack_2`, `warehouse_pack_3`, `warehouse_pack_4`, `warehouse_pack_4_saturday`, `warehouse_shipping_1`, `warehouse_shipping_2`, `warehouse_shipping_2_saturday`, `front_office_1`, `front_office_2`, `front_office_3`, `front_office_4`, `sales_metro_1`, `sales_metro_2`, `sales_metro_3`, `sales_valley_1`, `sales_valley_2`, `sales_coast_gorge_1`, `sales_coast_gorge_2`, `sales_central_south_1`, `sales_central_south_2`, `sales_central_south_3`, `dispatch_desk_1`, `dispatch_desk_2`, `ar_desk_1`, `ar_desk_2`, `ar_desk_3`, `credit_desk_1`, `payroll_desk_1`, `people_desk_1`, `people_desk_2`, `pay_run`, `dunning_run`, `month_end_close`.
- `team` (VARCHAR): The team whose seat it is, as in `dim_employee.work_queue`. Values: `front_office`, `sales_metro`, `sales_valley`, `sales_coast_gorge`, `sales_central_south`, `dispatch_desk`, `ar_desk`, `credit_desk`, `payroll_desk`, `people_desk`, `support_senior`, `support_pod_a`, `support_pod_b`, `field_metro`, `field_valley`, `field_coast_gorge`, `field_central_south`, `warehouse_receiving`, `warehouse_pick`, `warehouse_pack`, `warehouse_shipping`.
- `shift_type` (VARCHAR): Which kind of shift it is: weekday_shift, saturday_shift, on_call_evening or on_call_weekend. Values: `weekday_shift`, `saturday_shift`, `on_call_evening`, `on_call_weekend`.
- `roster` (VARCHAR): The roster it is on: field, support, warehouse or office.
- `roster_version` (VARCHAR): The version of that roster.

### fact_shift

One planned shift of one seat on the roster. Who holds the seat is in `fact_roster_assignment`, and who was missing from it in `fact_shift_cover`; a shift with no holder and no cover was worked by nobody. The runs of the finance calendar are in `fact_finance_run`.

- `shift_pattern_id` (BIGINT, joins `dim_shift_pattern.shift_pattern_id`): Which `dim_shift_pattern` this row belongs to; NULL when there is none in that table.
- `starts_at` (TIMESTAMP): When it starts, by the roster.
- `starts_date_key` (INTEGER, joins `dim_date.date_key`): The day of `starts_at`, as `yyyymmdd`.
- `ends_at` (TIMESTAMP): When it ends, by the roster.
- `status` (VARCHAR): held once its time has come, whether anybody worked it or not; scheduled on the shifts after the data ends. No shift here was cancelled.
  - `scheduled`: The occurrence is planned and has not yet resolved.
  - `held`: The occurrence took place with an operator (terminal).
  - `cancelled`: The occurrence did not take place: no operator or cover was available (terminal).

### fact_roster_assignment

One person's place on the roster: the seat they hold, and since when. Everybody is on the pay run as well, and those places are left out.

- `employee_id` (VARCHAR, joins `dim_employee.employee_id`): Which `dim_employee` this row belongs to; NULL when there is none in that table.
- `shift_pattern_id` (BIGINT, joins `dim_shift_pattern.shift_pattern_id`): Which `dim_shift_pattern` this row belongs to; NULL when there is none in that table.
- `assigned_at` (TIMESTAMP): When they were put on it. A seat drawn up in advance has its holder before its first shift.
- `status` (VARCHAR): active while they hold the seat; ended when the roster was drawn up anew; withdrawn when they left.
  - `active`: The enrollment stands and wakes at each held occurrence.
  - `ended`: The enrollment closed at version expiry: its policy is to lapse, or there is no successor version to carry it to (terminal).
  - `lapsed`: The enrollment closed at version expiry because the successor version has no same-named service to carry it to (terminal).
  - `withdrawn`: The record ended the enrollment by unenrolling (terminal).
- `last_changed_at` (TIMESTAMP): When the status last changed: on an ended or withdrawn place, when it stopped.

### fact_finance_run

One run of the finance calendar: a payday, the sending of reminders, or the closing of a month's books.

- `run_type` (VARCHAR): pay_run (`fact_payslip`), dunning_run (`fact_reminder`) or month_end_close. Values: `field_metro_1`, `field_metro_2`, `field_metro_3`, `field_metro_4`, `field_valley_1`, `field_valley_2`, `field_valley_3`, `field_coast_gorge_1`, `field_coast_gorge_2`, `field_central_south_1`, `field_central_south_2`, `field_central_south_3`, `field_metro_1_evenings`, `field_metro_1_weekend`, `field_metro_2_evenings`, `field_metro_2_weekend`, `field_metro_3_evenings`, `field_metro_3_weekend`, `field_metro_4_evenings`, `field_metro_4_weekend`, `field_valley_1_evenings`, `field_valley_1_weekend`, `field_valley_2_evenings`, `field_valley_2_weekend`, `field_valley_3_evenings`, `field_valley_3_weekend`, `field_coast_gorge_1_evenings`, `field_coast_gorge_1_weekend`, `field_coast_gorge_2_evenings`, `field_coast_gorge_2_weekend`, `field_central_south_1_evenings`, `field_central_south_1_weekend`, `field_central_south_2_evenings`, `field_central_south_2_weekend`, `field_central_south_3_evenings`, `field_central_south_3_weekend`, `support_senior_1`, `support_senior_2`, `support_pod_a_1`, `support_pod_a_2`, `support_pod_a_3`, `support_pod_a_4`, `support_pod_b_1`, `support_pod_b_2`, `support_pod_b_3`, `warehouse_receiving_1`, `warehouse_receiving_2`, `warehouse_receiving_3`, `warehouse_receiving_3_saturday`, `warehouse_pick_1`, `warehouse_pick_2`, `warehouse_pick_3`, `warehouse_pick_4`, `warehouse_pick_5`, `warehouse_pick_6`, `warehouse_pick_6_saturday`, `warehouse_pick_7`, `warehouse_pick_7_saturday`, `warehouse_pack_1`, `warehouse_pack_2`, `warehouse_pack_3`, `warehouse_pack_4`, `warehouse_pack_4_saturday`, `warehouse_shipping_1`, `warehouse_shipping_2`, `warehouse_shipping_2_saturday`, `front_office_1`, `front_office_2`, `front_office_3`, `front_office_4`, `sales_metro_1`, `sales_metro_2`, `sales_metro_3`, `sales_valley_1`, `sales_valley_2`, `sales_coast_gorge_1`, `sales_coast_gorge_2`, `sales_central_south_1`, `sales_central_south_2`, `sales_central_south_3`, `dispatch_desk_1`, `dispatch_desk_2`, `ar_desk_1`, `ar_desk_2`, `ar_desk_3`, `credit_desk_1`, `payroll_desk_1`, `people_desk_1`, `people_desk_2`, `pay_run`, `dunning_run`, `month_end_close`.
- `starts_at` (TIMESTAMP): When it starts.
- `starts_date_key` (INTEGER, joins `dim_date.date_key`): The day of `starts_at`, as `yyyymmdd`.
- `ends_at` (TIMESTAMP): When it is done.

### dim_date

A calendar, one row per day, keyed by `yyyymmdd`.

One row per day, 2025-07-01 to 2027-03-31.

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

This is synthetic data, made with fabulexa-forge, which wrote this file with it. `cascade-dimensional-manifest.json` holds the same facts for tools, with the settings that made this dataset.
