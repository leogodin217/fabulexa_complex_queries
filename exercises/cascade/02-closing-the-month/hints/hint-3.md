# Hint 3: the credit notes and the payments

Were the sales right while you had only `dim_invoice`, and did they change when
you added a table? Then look at one single bill. This is the one for order
`SO-230280`:

```sql
select i.invoice_id, i.amount_cents, a.payment_id, a.amount_applied_cents
from dim_invoice as i
join fact_payment_application as a on a.invoice_id = i.invoice_id
where i.order_id = 'SO-230280';
```

How many rows do you get for this one bill? What would `sum(i.amount_cents)` make
of them?

A join gives a row for every pair that fits. A bill with two payments comes
out twice, and its amount is there twice. The same happens with credit notes.

So make sure there is only one row for each bill **before** you join. Add up
the payments by bill, in a query of its own:

```sql
select invoice_id, sum(amount_applied_cents) as paid_cents
from fact_payment_application
group by invoice_id
```

Do the same for the credit notes. Then join these two results to `dim_invoice`.
A `with` helps: it gives a small query a name, and you can use it like a table.

```sql
with payment as (
    select invoice_id, sum(amount_applied_cents) as paid_cents
    from fact_payment_application
    group by invoice_id
),
credit as (
    select ...
)
select ...
from dim_invoice as i
left join payment as p on p.invoice_id = i.invoice_id
...
```

`sum(distinct ...)` does not help. It leaves out every amount that is there
already, also when it belongs to another bill.

**The month.** You need no date from the payments or the credit notes. Once they
are joined to their bill, the month of the bill is on the same row.

Next: hint 4 is about bills that were not paid, or have no credit note.
