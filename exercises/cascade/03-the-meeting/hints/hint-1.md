# Hint 1: the two side by side

**Make each query small first.** You need two results with three lines each: the
month and the sales.

- From the query for Desmond, keep the `where` and the sum. If it is your own from 01, take out the names, the
  territories and the joins that brought them in: everything you still need is in
  `dim_order`. If you had a column for each month, take one plain
  `sum(amount_cents)` and `group by month(placed_at)`.
- From the query for Philip, keep the month and the sales. They come from
  `dim_invoice` alone.

If you would like to see how small they can be, look into `ready/`.

**Then put them together.** Give each small query a name with `with`, and join the two
on the month:

```sql
with desmond as (
    select month(placed_at) as sales_month, ... as sales
    from dim_order
    ...
),
philip as (
    select month(issued_at) as sales_month, ... as sales
    from dim_invoice
    ...
)
select d.sales_month, d.sales as desmond_sales, p.sales as philip_sales
from desmond as d
join philip as p on p.sales_month = d.sales_month
order by d.sales_month;
```

There is a comma between the two parts, and none after the last one. Inside the
brackets there is no semicolon.

Why not join `dim_order` and `dim_invoice` first and add up after that? Because then
each row has two days on it, the day of the order and the day of the bill, and you can
group by only one of them. Add up each side by its own day, and join the results.

Next: hint 2 is about the orders that were billed later.
