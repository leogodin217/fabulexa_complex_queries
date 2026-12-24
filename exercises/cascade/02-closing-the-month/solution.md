# 02: Closing the month, solution

## The query

```sql
-- Philip: the lines of the three months add up, once you count what was written
-- off. That is $4,844.00 on 17 bills, from two customers who went out of
-- business: Glisan Filter and The Mill Pond Inn. July and August are finished. For
-- September, 20 bills are still open, together $26,645.50.
with credit as (
    select invoice_id, sum(amount_cents) as credited_cents
    from fact_credit_note
    group by invoice_id
),
payment as (
    select invoice_id, sum(amount_applied_cents) as paid_cents
    from fact_payment_application
    group by invoice_id
)
select
    month(i.issued_at)              as bill_month,
    sum(i.amount_cents) / 100       as sales,
    sum(c.credited_cents) / 100     as credited,
    sum(p.paid_cents) / 100         as paid,
    sum(case when i.status = 'written_off'
             then i.amount_cents - coalesce(c.credited_cents, 0) - coalesce(p.paid_cents, 0)
             else 0 end) / 100      as written_off,
    sum(i.balance_cents) / 100      as still_owed
from dim_invoice as i
left join credit  as c on c.invoice_id = i.invoice_id
left join payment as p on p.invoice_id = i.invoice_id
where i.issued_at >= '2026-07-01'
  and i.issued_at <  '2026-10-01'
group by month(i.issued_at)
order by bill_month;
```

| bill_month | sales | credited | paid | written_off | still_owed |
|---:|---:|---:|---:|---:|---:|
| 7 | 747,743.50 | 5,898.00 | 741,464.50 | 381.00 | 0.00 |
| 8 | 655,908.50 | 3,852.00 | 648,422.50 | 3,634.00 | 0.00 |
| 9 | 847,478.50 | 12,002.50 | 808,001.50 | 829.00 | 26,645.50 |

Every line adds up. September: 847,478.50 minus 12,002.50 minus 808,001.50
minus 829.00 is 26,645.50.

There are other good ways to write it. You can put the small queries in brackets
in the `from`, without a `with`. Or you can make three reports by month, one for
the bills, one for the credit notes and one for the payments, and join them on the
month.

## Step 1: add up first, then join

If your sales were right the first time, well done. Read on anyway, because the
first query most people would write is this one:

```sql
from dim_invoice as i
left join fact_payment_application as a on a.invoice_id = i.invoice_id
left join fact_credit_note as c on c.invoice_id = i.invoice_id
```

It runs, and this is what it gives:

| bill_month | sales | sales, joined at once |
|---:|---:|---:|
| 7 | 747,743.50 | 785,306.50 |
| 8 | 655,908.50 | 691,514.50 |
| 9 | 847,478.50 | 913,311.00 |

Nothing about $913,311.00 looks wrong. But it is $65,832.50 too much.

The reason is in the rows. A join gives one row for each pair that fits. The bill
for order `SO-230280` was paid in two parts:

| invoice_id | amount | payment_id | amount applied |
|---|---:|---:|---:|
| INV-207089 | 20,278.50 | 9415 | 64.00 |
| INV-207089 | 20,278.50 | 9873 | 20,214.50 |

The payments are right: each stands there once. But the bill stands there
twice, so `sum(i.amount_cents)` counts $20,278.50 two times. In these three
months, 227 bills were paid in two parts. Two bills have two credit notes; there
the payment is counted twice too.

Credited and still owed were right in that query, but only by luck. In these
months, no bill that was paid in two parts has a credit note or an open balance.

When you add up the payments by bill first, there is one row for each bill. Then
the join cannot repeat anything.

`sum(distinct i.amount_cents)` does not help. It counts bills with
the same amount only once: September would be $648,813.50.

**To remember:** before you join, ask how many rows the other table has for one
row of yours. If it can be more than one, add it up first. And after each join,
look at a number you know already. It must not move.

## Step 2: the bills that do not add up

After step 1, a little is left over in every month: $381.00, $3,634.00 and
$829.00. The months cannot tell you why. The single bills can:

```sql
with credit as (
    select invoice_id, sum(amount_cents) as credited_cents
    from fact_credit_note
    group by invoice_id
),
payment as (
    select invoice_id, sum(amount_applied_cents) as paid_cents
    from fact_payment_application
    group by invoice_id
)
select
    i.invoice_id, a.name, a.status as account_status, i.status as bill_status,
    (i.amount_cents - coalesce(c.credited_cents, 0) - coalesce(p.paid_cents, 0)
        - i.balance_cents) / 100 as left_over
from dim_invoice as i
join dim_account as a on a.account_id = i.account_id
left join credit  as c on c.invoice_id = i.invoice_id
left join payment as p on p.invoice_id = i.invoice_id
where i.issued_at >= '2026-07-01'
  and i.issued_at <  '2026-10-01'
  and i.amount_cents - coalesce(c.credited_cents, 0) - coalesce(p.paid_cents, 0)
      <> i.balance_cents
order by i.issued_at;
```

It gives 17 bills, and all of them have the status `written_off`. Five are of
Glisan Filter and twelve of The Mill Pond Inn. Both ran out of money in October
2026. In December Cascade closed their accounts, gave up the money and set the
balance of these bills to zero. (The ticket does not ask for the dates. They are
in `fact_account_standing`, which has every status a customer went through.)

So nothing is wrong with the data, and nothing is wrong with your query. The
money was not paid and is not owed. It is lost, so it needs a column of its own.

The same is true of the whole table. There are 18,392 bills, and 18,307 of them
add up to the cent. The other 85 are the ones that were written off.

The fifth column could also be just sales minus credited minus paid minus still
owed. The amounts are the same. But such a column closes every line, also when a
join is wrong. With the query that joins everything at once it would say $66,500.50
for September, and the report would still seem to add up. Only the bills tell you
the reason.

**To remember:** when a report does not add up by a small amount, do not hide the
difference. Go down to the single rows until you can say what it is.

## The smaller things

- **The last day.** `issued_at` has a time, so `between '2026-07-01' and
  '2026-09-30'` stops at midnight, when 30 September begins. That loses 65 bills
  and $36,225.50.
- **The year.** `month(issued_at) in (7, 8, 9)` alone also takes the summer of
  2025: bills that were still open when this data begins. That is 262 more bills,
  for $144,786.50.
- **Bills without a payment or a credit note.** In these months 39 bills have no
  payment, and 3,590 have no credit note. A plain `JOIN` drops them. A `LEFT JOIN`
  keeps them. On a bill without a credit note,
  `amount_cents - credited_cents` is empty (`NULL`). `coalesce(credited_cents, 0)`
  puts a zero there.
- **Still owed.** Take it from `balance_cents`. If you work it out from the other
  three amounts, the lost money looks as if somebody still owes it, and you never
  see that there is a question.
- **Written off.** It is what was left of the bill, not the whole bill. Two of the
  17 bills had a credit note before, together $133.00.
- **The whole bill.** The delivery charge is already in `amount_cents`.
- **Rounding.** Round after you add up. If each bill is rounded to whole dollars
  first, September is $113.50 off.
