# 01: The sales review, solution

## The query

```sql
select
    coalesce(e.name, 'No rep')                                              as rep,
    t.name                                                                  as territory,
    sum(case when month(o.placed_at) = 7 then o.amount_cents end) / 100     as july,
    sum(case when month(o.placed_at) = 8 then o.amount_cents end) / 100     as august,
    sum(case when month(o.placed_at) = 9 then o.amount_cents end) / 100     as september
from dim_order as o
left join dim_employee  as e on e.employee_id  = o.sales_rep_id
left join dim_territory as t on t.territory_id = e.territory_id
where o.placed_at >= '2026-07-01'
  and o.placed_at <  '2026-10-01'
  and o.status <> 'cancelled_before_pick'
group by e.name, t.name
order by t.name, e.name;
```

| rep | territory | july | august | september |
|---|---|---:|---:|---:|
| Heather Stroud | Central & South | 71,372.50 | 76,013.50 | 131,916.50 |
| Marcus Tillery | Central & South | 37,704.00 | 43,410.00 | 21,327.50 |
| Lakshmi Venkataraman | Coast & Gorge | 18,178.00 | 13,947.00 | 25,685.50 |
| Signe Maki | Coast & Gorge | 30,055.00 | 17,444.50 | 28,481.00 |
| Jasmine Oyelaran | Metro | 256,951.00 | 202,587.00 | 249,906.50 |
| Kyle Brandstetter | Metro | 160,492.00 | 132,956.50 | 196,410.00 |
| Blake Sorrels | Valley | 6,196.00 | 74,726.50 | 74,234.50 |
| Nadia Farrokh | Valley | 158,835.00 | 128,210.50 | 87,404.00 |
| No rep | | | | 1,520.00 |

Together that is $2,245,964.50, from 3,765 orders. The small query from the
ticket gives the same number:

```sql
select sum(amount_cents) / 100 as sales
from dim_order
where placed_at >= '2026-07-01'
  and placed_at <  '2026-10-01'
  and status <> 'cancelled_before_pick';
```

With one line for each rep and month there is no `CASE`. You group by the month:

```sql
select
    coalesce(e.name, 'No rep')      as rep,
    t.name                          as territory,
    month(o.placed_at)              as sales_month,
    sum(o.amount_cents) / 100       as sales
from dim_order as o
left join dim_employee  as e on e.employee_id  = o.sales_rep_id
left join dim_territory as t on t.territory_id = e.territory_id
where o.placed_at >= '2026-07-01'
  and o.placed_at <  '2026-10-01'
  and o.status <> 'cancelled_before_pick'
group by e.name, t.name, month(o.placed_at)
order by t.name, e.name, sales_month;
```

If your query looks different and the check says all is right, yours is just as
good. For a report that goes to a meeting, `monthname(o.placed_at)` is nicer to
read than 7, 8 and 9.

## Which rep?

Two of your tables have a `sales_rep_id`, and they do not mean the same thing:

- `dim_order.sales_rep_id` is the rep who looked after the customer **when the
  order was placed**. It never changes.
- `dim_account.sales_rep_id` is the rep who looks after the customer **now**.
  "Now" is the end of the data, 31 December 2026.

Desmond asks what each rep sold in the third quarter. That is the rep on the
order.

If you took that one, well done. Read on anyway, because it is easy to take
the other one. If you go from the order to the customer to
find the territory, the customer's `sales_rep_id` is right there. The query
runs, and even the total is right. This is what it does to the report:

| rep | rep on the order | rep of the customer now |
|---|---:|---:|
| Jasmine Oyelaran | 709,444.50 | 706,685.50 |
| Kyle Brandstetter | 489,858.50 | 489,858.50 |
| Nadia Farrokh | 374,449.50 | 287,526.50 |
| Heather Stroud | 279,302.50 | 248,324.00 |
| Blake Sorrels | 155,157.00 | 238,256.00 |
| Marcus Tillery | 102,441.50 | not in the report |
| Signe Maki | 75,980.50 | 75,980.50 |
| Lakshmi Venkataraman | 57,810.50 | 57,810.50 |
| Piotr Zielonka | not in the report | 132,621.00 |
| No rep | 1,520.00 | 8,902.00 |
| **Total** | **2,245,964.50** | **2,245,964.50** |

Marcus Tillery sold $102,441.50 in the quarter and left Cascade on 11 September
2026. Other reps took over the customers. At the end of the year, the customers
behind those orders are all with Piotr Zielonka. So Marcus is gone from the
report, and Piotr has $132,621.00.

But Piotr started on 26 October 2026. The quarter was over by then.

Adding up cannot find this mistake, because every order is still there once.
Reading the report can. Everybody in that meeting knows that Piotr was not there
in the summer. You are new and do not know, but `hired_at` and `left_at` in
`dim_employee` tell you. That is why it pays to read a report as the person who
gets it: look at the names, and ask if each line can be true.

The same look at `dim_employee` answers another question. Blake Sorrels has very
little in July. Is that a mistake? No: Blake started on
6 July 2026, and the first order with Blake as the rep is from 29 July.

**To remember:** when two tables have a column with the same name, look up what
each one means. For something that happened in the past, look for the value that
was written down at that time.

## The smaller things

- **The last day.** `placed_at` has a time, so `between '2026-07-01' and
  '2026-09-30'` stops at midnight, when 30 September begins. That loses 48
  orders and $22,687.50. Use `>=` the first day and `<` the day after the last.
- **Cancelled orders.** The status is `cancelled_before_pick`. A filter on
  `'cancelled'` runs without an error and removes nothing. 13 orders in the
  quarter were cancelled, for $8,382.00.
- **Goods only.** `amount_cents` is the goods. The delivery charges are in
  a column of their own.
- **Orders without a rep.** Three orders in September, $1,520.00, came in while
  the customer had no rep. A plain `JOIN` to `dim_employee` drops them, and
  the report no longer adds up. A `LEFT JOIN` keeps them.
- **The territory.** You can take it from the rep or from the city of the
  customer. In this quarter both give the same for every order that has a rep.
- **Rounding.** Round after you add up. If each order is rounded to whole
  dollars first, the small differences add up to $312.50 over the quarter.
