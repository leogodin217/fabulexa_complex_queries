# 03: The meeting, solution

## The short answer

Both numbers are right. They answer different questions, and they need different
names.

| Month | Goods ordered (Desmond) | minus: billed later | plus: ordered earlier | plus: delivery charges | Amount billed (Philip) |
|---|---:|---:|---:|---:|---:|
| July | 739,783.50 | 42,103.00 | 48,338.00 | 1,725.00 | 747,743.50 |
| August | 689,295.50 | 77,050.00 | 42,103.00 | 1,560.00 | 655,908.50 |
| September | 816,885.50 | 49,937.00 | 77,050.00 | 3,480.00 | 847,478.50 |
| August to September | + 18.5 % | | | | + 29.2 % |

Every line ends at Philip's number, with nothing left over.

Look at the $77,050.00. It is there twice. These are the orders that were placed in
August and billed in September. On Philip's page they are not in August, so his August
is small. They are in September, so his September is big. That is why his growth is so
much higher. One single order, `SO-230280`, is $20,278.50 of it: placed on 25 August,
billed on 3 September.

So the person who said "the calendar" was right about nearly all of it. The delivery
charges are part of it too, but they are small.

## What to say in the meeting

Something like this is enough:

> "If somebody asks you how sales went, say that customers ordered 18.5 percent more. That
> is Desmond's number. Philip's is right too, but it counts what we billed. Orders for
> $77,050 were placed in August and billed in September, so his August is smaller and his
> September is bigger. I suggest that we stop calling both of them sales: one is *goods
> ordered*, the other is *amount billed*. There is one report with both, and it shows how
> to get from one to the other."

## Step 1: side by side

```sql
with ordered as (
    select month(placed_at) as sales_month, sum(amount_cents) / 100 as dollars
    from dim_order
    where placed_at >= '2026-07-01'
      and placed_at <  '2026-10-01'
      and status <> 'cancelled_before_pick'
    group by month(placed_at)
),
billed as (
    select month(issued_at) as sales_month, sum(amount_cents) / 100 as dollars
    from dim_invoice
    where issued_at >= '2026-07-01'
      and issued_at <  '2026-10-01'
    group by month(issued_at)
)
select o.sales_month, o.dollars as desmond_sales, b.dollars as philip_sales
from ordered as o
join billed as b on b.sales_month = o.sales_month
order by o.sales_month;
```

This is what is different when you read the two queries next to each other:

| | Desmond | Philip |
|---|---|---|
| What is counted | orders | bills |
| On which day | the day the order was placed | the day the bill was issued |
| Which amount | goods only | the whole bill, with the delivery charge |
| What is left out | the cancelled orders | nothing |

Cancelled orders have no bill, so they are in neither of the two numbers. That is why
they have no column in the bridge.

## Step 2: the bridge

**2a, billed later.** The month of the bill comes after the month of the order. The line
is the month of the order.

```sql
select month(o.placed_at) as sales_month, sum(o.amount_cents) / 100 as billed_later
from dim_order as o
join dim_invoice as i on i.order_id = o.order_id
where o.placed_at >= '2026-07-01'
  and o.placed_at <  '2026-10-01'
  and month(i.issued_at) > month(o.placed_at)
group by month(o.placed_at)
order by sales_month;
```

**2b, ordered earlier.** The same orders, seen from the other side. The dates and the
line are now those of the bill.

```sql
select month(i.issued_at) as sales_month, sum(o.amount_cents) / 100 as ordered_earlier
from dim_order as o
join dim_invoice as i on i.order_id = o.order_id
where i.issued_at >= '2026-07-01'
  and i.issued_at <  '2026-10-01'
  and month(i.issued_at) > month(o.placed_at)
group by month(i.issued_at)
order by sales_month;
```

**2c, delivery charges.** One table, by the month of the bill.

```sql
select month(issued_at) as sales_month, sum(delivery_charge_cents) / 100 as delivery_charges
from dim_invoice
where issued_at >= '2026-07-01'
  and issued_at <  '2026-10-01'
group by month(issued_at)
order by sales_month;
```

What leaves one month arrives in the next: $42,103.00 leaves July and arrives in August,
$77,050.00 leaves August and arrives in September. Over the whole quarter most of it
cancels out. Goods ordered are $2,245,964.50, the amount billed is $2,251,130.50, and
only $5,166.00 is left between them, although September alone is $30,593.00 apart. The
shorter the time you look at, the more the day matters.

## Step 3: the decision

First, which reason is it?

| The difference | The reason | What to do |
|---|---|---|
| Billed later, ordered earlier | Another day. The order is in both numbers, once | Two numbers, two names |
| Delivery charges | Another amount for the same order | Two numbers, two names. If this were the only difference, you could also agree on one amount and have one number |
| Corinne's $819,975.50 | The same count, with other rows: four cancelled orders are in it, $3,090.00 | One number. Say in the definition that cancelled orders are left out |

No `WHERE` turns Desmond's number into Philip's. A `WHERE` can only take rows away. It
cannot move an order from August to September.

With Corinne it is different. One line, `status <> 'cancelled_before_pick'`, makes the two
numbers the same. So that is one number with a filter, and it needs no name of its own.

The third reason, a mistake, did not come up in the meeting. If you did exercise 02, you
know one: join all the tables at once, and September is $913,311.00, because some bills
are in it twice. That is not another way to count sales. Here is a test: can you write one honest sentence that
says what the number counts? For Desmond's and Philip's you can. For that one you
cannot.

### A model answer

There is more than one good answer. This is one.

> **The reasons**
>
> - **Billed later, ordered earlier:** another day. Both of them have the order, but in
>   different months.
> - **Delivery charges:** another amount. Philip counts them and Desmond does not.
> - **Is there a `WHERE` that turns Desmond's number into Philip's?** No. A filter takes rows
>   away. It does not move an order to another month.
>
> **The definitions**
>
> **Goods ordered:** the goods on all orders that were placed in the month, in dollars,
> without delivery charges and without the orders that were cancelled.
>
> **Amount billed:** the full amount of all bills that were issued in the month, in
> dollars, with the delivery charges on them and before any credit notes. No bill is
> left out.
>
> **For Marian**
>
> When somebody asks how much we sold in September, say that customers ordered
> 18.5 percent more than in August. The 29.2 percent is right too, but it answers another
> question: how much more we billed. Orders for $77,050 were placed in August and billed in
> September, so on Philip's page August is smaller and September is bigger. The delivery
> charges are only $1,560 and $3,480 of it. I suggest that we stop using the word "sales"
> alone in reports: use goods ordered for how well we are selling, and amount billed for the
> accounts and for the money we can expect.

(A credit note takes something off a bill later, because goods came back, for example. If
you did not do 02, you could not know that Philip's number does not count them.)

### The best case against it

Somebody can say this to you in the meeting, and it is not a bad point:

> "With two numbers, everybody picks the one that looks better this month. A company needs
> **one** number that it calls sales, or the same talk starts again every time. The bank and
> the accountant look at the bills. So sales is the amount billed, full stop, and Desmond's
> number is called orders."

The first part has an answer: agree now, before anybody knows the next numbers, which
number is for which question. Then nobody can pick.

What speaks for the rest: people will go on saying "sales", whatever a report says, and
then it is good when the word means one thing. What speaks against it: an order of 31 August is
then a sale of September, because the bill comes when the last box has left the
warehouse. Somebody who asks "how did we sell in August?" does not expect that.

Look closely, and you see that this answer has two numbers with two names as well. The
only question left is who gets the word "sales". That is for Marian to decide, and either
way works.

Both answers have the same core: **two numbers, two names, and nobody can take one for the
other**. An answer that does not have this is not finished. "Sales" and "finance sales",
for example, will both be called sales again by next week. An average of the two,
or a filter that is meant to close the gap, is not an answer at all.

### Compare it with yours

- Could a new colleague build the number from your sentence? It has to say what is
  counted, on which day, which amount, and what is left out.
- Does each number have a name of its own, and could nobody take one for the other?
- Does Marian know which number to use for which question?
- Does it say that nobody was wrong?

## Step 4: build it once

```sql
with ordered as (
    select month(placed_at) as sales_month, sum(amount_cents) / 100 as dollars
    from dim_order
    where placed_at >= '2026-07-01'
      and placed_at <  '2026-10-01'
      and status <> 'cancelled_before_pick'
    group by month(placed_at)
),
billed_later as (
    select month(o.placed_at) as sales_month, sum(o.amount_cents) / 100 as dollars
    from dim_order as o
    join dim_invoice as i on i.order_id = o.order_id
    where o.placed_at >= '2026-07-01'
      and o.placed_at <  '2026-10-01'
      and month(i.issued_at) > month(o.placed_at)
    group by month(o.placed_at)
),
ordered_earlier as (
    select month(i.issued_at) as sales_month, sum(o.amount_cents) / 100 as dollars
    from dim_order as o
    join dim_invoice as i on i.order_id = o.order_id
    where i.issued_at >= '2026-07-01'
      and i.issued_at <  '2026-10-01'
      and month(i.issued_at) > month(o.placed_at)
    group by month(i.issued_at)
),
billed as (
    select
        month(issued_at)                    as sales_month,
        sum(amount_cents) / 100             as dollars,
        sum(delivery_charge_cents) / 100    as delivery_dollars
    from dim_invoice
    where issued_at >= '2026-07-01'
      and issued_at <  '2026-10-01'
    group by month(issued_at)
)
select
    o.sales_month,
    o.dollars               as goods_ordered,
    l.dollars               as billed_later,
    e.dollars               as ordered_earlier,
    b.delivery_dollars      as delivery_charges,
    b.dollars               as amount_billed,
    o.dollars - l.dollars + e.dollars + b.delivery_dollars - b.dollars as left_over
from ordered as o
join billed_later    as l on l.sales_month = o.sales_month
join ordered_earlier as e on e.sales_month = o.sales_month
join billed          as b on b.sales_month = o.sales_month
order by o.sales_month;
```

The delivery charges and the amount billed come from the same bills, so one part gives
both. Five parts are just as good.

It looks long, but it is only your small queries, one after the other. You tested
each of them alone, so there is little that can go wrong now.

Each number is worked out by itself, and `left_over` compares them. If somebody
changes one part next year and it goes wrong, this column is no longer 0 and shows
it.

**And next month?** This query knows three months only, because Marian asked for three. To
use it every month, take the dates out of the `WHERE` in every part, and write
`date_trunc('month', ...)` in place of `month(...)` everywhere. That one knows the year
too. With `month()` alone, an order of December with a bill of January goes wrong, because
1 is not greater than 12. The newest month also needs one more column, for the orders that
have no bill yet. The last part of this page is about that.

**To remember:** when two reports do not agree, do not begin with "who is wrong?". Put them
next to each other, and explain the difference line by line until nothing is left. Then
you know if you need a filter, a second name or a repair.

## The smaller things

- **The bill has the delivery charge in it.** With `i.amount_cents` in 2b, the bridge is $60
  to $120 off each month, because those charges are also in 2c.
- **Two date filters.** In 2a, a second filter on `issued_at` loses all of September: those
  bills are from October. In 2b, a filter on `placed_at` loses July.

## If you did more: October to December 2026

| Month | Goods ordered | minus: billed later | plus: ordered earlier | plus: delivery charges | minus: no bill yet | Amount billed |
|---|---:|---:|---:|---:|---:|---:|
| October | 863,740.50 | 58,788.00 | 49,937.00 | 3,675.00 | 0.00 | 858,564.50 |
| November | 868,053.50 | 80,071.50 | 58,788.00 | 3,780.00 | 0.00 | 850,550.00 |
| December | 1,145,148.00 | 0.00 | 80,071.50 | 5,430.00 | 23,842.00 | 1,206,807.50 |

In December $23,842.00 is left over. These are 40 orders that have no bill at the end of
the data. Most of them wait for goods, or lie packed in the warehouse. Their
bills come in January or later, but the data stops before that. So the new column is "no bill yet":

```sql
select month(o.placed_at) as sales_month, count(*) as orders, sum(o.amount_cents) / 100 as no_bill_yet
from dim_order as o
left join dim_invoice as i on i.order_id = o.order_id
where o.placed_at >= '2026-10-01'
  and o.placed_at <  '2027-01-01'
  and i.invoice_id is null
  and o.status <> 'cancelled_before_pick'
group by month(o.placed_at)
order by sales_month;
```

"Billed later" gives no line at all for December, and "no bill yet" none for October and
November. A plain `JOIN` on the month then drops those months from the report. Use a
`LEFT JOIN`, and `coalesce(..., 0)` for the empty amounts. The same is true for the very first month of
the data, October 2025: it has nothing that was ordered earlier.
