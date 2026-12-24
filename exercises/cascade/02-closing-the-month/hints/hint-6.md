# Hint 6: the fifth column

You have found the bills that do not add up, and they all have the same `status`:
`written_off`. The customer is gone, and Cascade no longer expects the money. So
nothing is owed on them any more, although nobody paid.

The fifth column is the money that was lost in this way. For one bill that is not
the whole bill, but what was left of it: the amount, less what was credited, less
what was paid. Some of these bills had a credit note before.

For the report, add this up for the written-off bills only:

```sql
sum(case when i.status = 'written_off'
         then i.amount_cents - coalesce(...) - coalesce(...)
         else 0 end) / 100 as written_off
```

Now take sales, less credited, less paid, less written off, less still owed.
Every line must give 0.
