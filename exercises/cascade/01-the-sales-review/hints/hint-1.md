# Hint 1: where to begin

Begin with one table and no joins. Everything the report counts is in
`dim_order`: the day, the amount, the status and the rep.

Look at a few rows first:

```sql
select order_id, placed_at, status, amount_cents, delivery_charge_cents, sales_rep_id
from dim_order
limit 10;
```

Then make the smallest report you can: the sum of the goods for each
`sales_rep_id`. It has numbers like `E-0107` in place of names, and all fifteen
months in it. That is fine for now. Add one thing at a time and run it each
time: the dates, then the cancelled orders, then the names, then the months.

Next: hint 2 is about the dates.
