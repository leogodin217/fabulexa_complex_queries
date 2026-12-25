# Hint 2: the dates

`placed_at` is a day **with a time**. `'2026-09-30'` is a day without one, and
DuckDB reads it as 30 September at midnight, when that day begins. So this
filter loses nearly all of 30 September:

```sql
where placed_at between '2026-07-01' and '2026-09-30'   -- stops too early
```

The safe way is to say where the quarter begins, and where the next one begins:

```sql
where placed_at >= '2026-07-01'
  and placed_at <  '2026-10-01'
```

Now look up `min(placed_at)` and `max(placed_at)` with your filter, as the
ticket says under "Check it yourself".

Next: hint 3 is about what counts.
