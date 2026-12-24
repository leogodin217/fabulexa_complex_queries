# Hint 1: where to begin

Begin with one table and no joins. A bill is one row in `dim_invoice`, and two of
the four amounts are already there: the whole bill and what is still owed on it.

Look at a few rows first:

```sql
select invoice_id, issued_at, amount_cents, delivery_charge_cents, balance_cents, status
from dim_invoice
limit 10;
```

Then make the smallest report you can: the sum of `amount_cents` and the sum of
`balance_cents`, one line for each month, for July to September 2026. Check it as
the ticket says, and write down the sales of each month.

Only then go on to the credit notes and the payments. Add one table at a time.
Each time, look at the sales again: they were right, so they must stay the same.

Next: hint 2 is about the bills of a month.
