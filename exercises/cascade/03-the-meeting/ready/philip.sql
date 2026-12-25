-- Sales as in the report for Philip: bills by the day they were issued, the whole bill with the delivery charge on it.
select
    month(issued_at)            as sales_month,
    sum(amount_cents) / 100     as sales
from dim_invoice
where issued_at >= '2026-07-01'
  and issued_at <  '2026-10-01'
group by month(issued_at)
order by sales_month;
