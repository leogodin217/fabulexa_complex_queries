# Hint 3: what counts

**Cancelled orders.** Before you filter on a column, look at the values in it:

```sql
select status, count(*)
from dim_order
group by status
order by status;
```

There is no status that is just `cancelled`. If you compare with a value that
does not exist, DuckDB gives no error: the filter does nothing. Find the right
value in the list.

**The goods.** An order has two amounts. `amount_cents` is the goods and
`delivery_charge_cents` is the delivery. They are kept apart, so there is
nothing to subtract: use the first and leave the second alone.

**Dollars.** Order `SO-230280` has `2027850` in `amount_cents`. Divided by 100,
that is $20,278.50. In DuckDB `/` keeps the cents. In some other databases it
drops them for whole numbers; there you write `/ 100.0`. Add up first, and
divide and round last.

Next: hint 4 is about the names and the territory.
