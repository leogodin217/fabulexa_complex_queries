# Hint 6: the total is right, but some reps are not

Then no order is lost and none is counted twice. Some orders are on the line of
the wrong person.

Take the reps the check names, and look them up:

```sql
select employee_id, name, hired_at, left_at
from dim_employee
where name in ('...', '...');
```

Compare `hired_at` and `left_at` with the quarter. Could each of them have sold
what your report says?

Then look at the join that brings in the name. Which column does it start from,
and in which table is that column? Follow the link of that table in the ticket,
and read what the column means.
