# Hint 2: billed later

Look at a few orders with their bills first:

```sql
select o.order_id, o.placed_at, i.issued_at, o.amount_cents
from dim_order as o
join dim_invoice as i on i.order_id = o.order_id
where o.placed_at >= '2026-07-01'
  and o.placed_at <  '2026-10-01'
order by o.placed_at desc
limit 20;
```

Every row is one order, with both of its days. These are the last orders of September.
Some have their bill in September too. Others have it in October, and those are the ones
you want.

**Later month.** `month()` works on both days. Keep the rows where the month of the bill
comes after the month of the order:

```sql
  and month(i.issued_at) > month(o.placed_at)
```

Comparing the days themselves (`issued_at > placed_at`) does not help: a bill always
comes after its order. (Within one year `month()` is enough. If a report goes over the
new year, December is 12 and January is 1. Then compare
`date_trunc('month', i.issued_at)` with `date_trunc('month', o.placed_at)`, which know
the year.)

**The dates.** Ask for July to September in `placed_at` only. An order of the end of
September has its bill in October, so a second date filter on `issued_at` would lose
the whole line of September.

**The amount.** Goods only: `o.amount_cents`, from the order.

**The month of the line** is the month in which the order was placed. That is where
Desmond has it.

You do not have to leave out the cancelled orders here. They have no bill, so the join
drops them.

Next: hint 3 is about the orders of an earlier month.
