# Hint 5: still owed, and the lines that do not add up

**Still owed** is on the bill: `balance_cents`. Do not work it out from the other
three amounts. If you do, the line always adds up, and you cannot see when
something is wrong.

**The lines that do not add up.** First make sure that the four amounts are right;
the check tells you. Then what is left over is small, and it comes from a few
bills. To find them, leave the months for a moment and look at single bills, in
a query of its own. Use the same joins, without the `GROUP BY`:

```sql
select i.invoice_id, i.status, i.amount_cents, ...
from dim_invoice as i
...
where ...
  and i.amount_cents
      - coalesce(..., 0)       -- credited
      - coalesce(..., 0)       -- paid
      <> i.balance_cents
```

`<>` means "is not the same as". If you get no rows, or too few to explain
the whole amount, look for a missing `coalesce` (hint 4): a comparison with an empty value
lets no row through.

What do these bills have in common? Look up what that word means in the
[table of the bills](../../../../datasets/cascade/README.md#dim_invoice).

Next: hint 6 is about the fifth column.
