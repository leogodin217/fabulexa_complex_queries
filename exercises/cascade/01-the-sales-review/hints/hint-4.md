# Hint 4: the names, the territory, and the orders without a rep

**The names.** A `sales_rep_id` is an `employee_id` in `dim_employee`, and that
table has the `name`.

**Orders without a rep.** Their `sales_rep_id` is empty (`NULL`). A plain
`JOIN` keeps only the rows that find a partner, so it drops these orders
and gives no error. A `LEFT JOIN` keeps every row of the table on its left:

```sql
from dim_order as o
left join dim_employee as e on ...
```

The name on such a line is `NULL`. `coalesce(e.name, 'No rep')` puts a label
there. If you join another table after this one, make that a `LEFT JOIN` too.

**The territory.** There are two ways to get there, and here they give the same
result:

- from the rep: `dim_employee` has a `territory_id`;
- from the customer: the order has a customer (`dim_account`), the customer a
  city (`dim_city`), and the city a `territory_id`.

The name of the territory is in `dim_territory`. More than one table has a
column called `name`, so write which one you mean: `e.name`, `t.name`. The
same goes for `status`: once you join, write `o.status`. If you forget, DuckDB
says `Ambiguous reference to column name`.

Next: hint 5 is about the months.
