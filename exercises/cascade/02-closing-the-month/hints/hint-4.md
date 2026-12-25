# Hint 4: bills without a payment or a credit note

Most bills have no credit note, and some have no payment. A plain `JOIN` keeps
only the rows that find a partner, so it drops those bills and gives no error.
A `LEFT JOIN` keeps every row of the table on its left, so put `dim_invoice`
first and use `LEFT JOIN` for the others.

On a bill without a credit note, the credited amount is then empty (`NULL`).
`sum()` skips empty values, so the four sums are fine. But a calculation with an
empty value in it gives an empty value:

```sql
i.amount_cents - c.credited_cents                -- NULL on a bill without a credit note
i.amount_cents - coalesce(c.credited_cents, 0)   -- what you want
```

`coalesce(x, 0)` gives `x`, or 0 when `x` is empty. You need it as soon as you calculate on single bills.

Next: hint 5 is about still owed, and the lines that do not add up.
