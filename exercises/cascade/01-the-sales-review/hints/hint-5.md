# Hint 5: the months

`month(placed_at)` gives 7, 8 or 9. There are two ways to use it. Pick the one
you like.

**A line for each rep and month.** Put the month in the `SELECT` and in the
`GROUP BY`:

```sql
select ..., month(o.placed_at) as sales_month, sum(...)
...
group by ..., month(o.placed_at)
```

**A column for each month.** Give every month a sum of its own, that adds up
only the orders of that month:

```sql
sum(case when month(o.placed_at) = 7 then o.amount_cents end) / 100 as july
```

The month then does not go into the `GROUP BY`.

If one rep has many lines for the same month, there is something else in your
`GROUP BY` that should not be there: the whole `placed_at`, for example, or the
customer.

Next: open hint 6 only when the check sends you there.
