# Hint 6: the report

You need no new SQL. You have two numbers in step 1 and three small queries in step 2.
Each gives one line for each month. Put all five into one `with`, and join them on the
month:

```sql
with ordered as (
    ...                        -- from step 1
),
billed as (
    ...                        -- from step 1
),
billed_later as (
    ...                        -- 2a
),
ordered_earlier as (
    ...                        -- 2b
),
delivery as (
    ...                        -- 2c
)
select
    o.sales_month,
    o.dollars       as ...,
    l.dollars       as billed_later,
    ...
from ordered as o
join billed_later as l on l.sales_month = o.sales_month
join ...
order by o.sales_month;
```

It is easier when the month and the amount have the same two names in every part. Leave
out the comment lines, the `order by` and the semicolon of the small queries when you
copy them in.

Add one part at a time and run it each time, so that you know where an error comes from.

**The names.** The check wants a different name for each of the two numbers. The column
gets its name from `as`. Without it, DuckDB makes up something like
`sum(amount_cents)`.

**A view.** A query that many people use can be saved in the database under a name. That is
a *view*. It takes one line in front of the query: `create view monthly_sales as`. Here you
open the database read-only, so leave that line out and keep the plain query in the file.
