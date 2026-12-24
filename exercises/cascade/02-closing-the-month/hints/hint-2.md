# Hint 2: the bills of a month

**The dates.** `issued_at` is a day **with a time**. `'2026-09-30'` is a day
without one, and DuckDB reads it as midnight, when 30 September begins. A filter
with `between '2026-07-01' and '2026-09-30'` loses the bills of that last day. Say
where July begins, and where October begins:

```sql
where issued_at >= '2026-07-01'
  and issued_at <  '2026-10-01'
```

**The year.** `month(issued_at)` gives 7, 8 or 9, but it does not know the year.
The table also has bills from the summer of 2025, that were still open when this
data begins. Keep the dates in
the `WHERE`, and use `month()` only to make the three lines.

**Which day.** A bill has two days: `issued_at`, when it was sent, and `due_at`,
when it should be paid. The ticket asks for the day it was issued.

**The whole bill.** `amount_cents` is everything on the bill. The delivery charge
is already in it. `delivery_charge_cents` only tells you how much of the bill that
is, so there is nothing to add and nothing to subtract.

**Dollars.** Add up first, and divide by 100 and round last. In DuckDB `/` keeps
the cents. In some other databases it drops them for whole numbers; there you
write `/ 100.0`.

Next: hint 3 is about the credit notes and the payments.
