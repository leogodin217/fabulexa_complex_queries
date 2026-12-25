-- Sales as in the report for Desmond: orders by the day they were placed, goods only, without the cancelled ones.
select
    month(placed_at)            as sales_month,
    sum(amount_cents) / 100     as sales
from dim_order
where placed_at >= '2026-07-01'
  and placed_at <  '2026-10-01'
  and status <> 'cancelled_before_pick'
group by month(placed_at)
order by sales_month;
