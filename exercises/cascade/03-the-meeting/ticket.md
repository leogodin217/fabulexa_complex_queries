# 03: The meeting

**From:** Marian Tolliver, General manager

**Date:** Wednesday, 20 January 2027

> Hello,
>
> This morning I had both of your reports in front of me: the sales review you
> made for Desmond, and the month close you made for Philip. Thank you for them.
> They are clear, and both of them are used.
>
> Then I asked what I thought was an easy question. How much did our sales grow
> from August to September? Desmond looked at his page and said 18.5 percent.
> Philip looked at his page and said 29.2 percent.
>
> It was quiet for a moment. Then somebody said that it must be the delivery
> charges, and somebody else said that it must be the calendar. We did not get
> any further. Nobody thinks that somebody made a mistake. But both pages say
> "sales", and I do not know which one to use when people ask me.
>
> Can you help us out? I would like three things:
>
> - **Where the difference comes from**, for July, August and September 2026. All of
>   it please, with nothing left over.
> - **What we call sales from now on.** One number or two? Write it down so that
>   Desmond, Philip and I all read it the same way.
> - **One report by month** that both of them can use, so that we do not have the
>   same talk again next month.
>
> We meet again on Wednesday the 27th, and I would like you to be there.
>
> Marian

## What you start with

Your own queries, from `01-the-sales-review/my_query.sql` and
`02-closing-the-month/my_query.sql`. Desmond leads the sales team, and asked what the
reps sold in each month. Philip looks after the accounts, and asked what was billed in
each month and what of it is paid.

Did you not do those two? Then use the two small queries in the folder `ready/`:
`desmond.sql` and `philip.sql`. But it is better with your own: then it is your two
reports that do not agree. If you have the time, do
[01](../01-the-sales-review/ticket.md) and [02](../02-closing-the-month/ticket.md) first.

## The tables

Two tables are enough.

| Table | One row for each | Columns to know |
|---|---|---|
| [`dim_order`](../../../datasets/cascade/README.md#dim_order) | order | `order_id`, `placed_at`, `status`, `amount_cents` (the goods), `delivery_charge_cents` |
| [`dim_invoice`](../../../datasets/cascade/README.md#dim_invoice) | bill | `invoice_id`, `order_id`, `issued_at`, `amount_cents` (the whole bill), `delivery_charge_cents` (the part of it that is for delivery) |

- The `order_id` on a bill says which order it is for. The bill is made when the last
  box of the order leaves the warehouse, on the same day or some days later.
- Every order of these three months has one bill by now. Only the cancelled ones have
  none.
- Look out: both tables have an `amount_cents`, and they are not the same. On the
  order it is the goods. On the bill it is the goods and the delivery charge.
- `_cents` is money in whole cents: `10950` is $109.50.

## Do it in four steps

You write five small queries, each in a file of its own. The files are there and wait for
you. To see what a query gives, and to check everything you have written so far:

```bash
scripts/run.sh cascade exercises/cascade/03-the-meeting/1-side-by-side.sql
scripts/check-answer.sh cascade 03
```

In each file, July to September 2026, one line for each month, amounts in dollars.

### Step 1: put the two side by side

File: `1-side-by-side.sql`. Three columns: the month, sales as Desmond has them,
sales as Philip has them.

From the first query you need only the sum of each month, so the names of the reps can
go. From the second you need only the month and the sales. That gives you two small
results with three lines each. (The two in `ready/` are that small already.) Join the two
results on the month. If you have never joined the results of two queries, open hint 1
now. It shows how.

**Check it yourself.** Work out the growth from August to September in both columns.
Do you get what Marian heard in the meeting?

Then put the two old queries next to each other and read them. What does each one
count, on which day, and which amount does it take? Write down every difference you
see, before you read step 2.

### Step 2: from one number to the other

Start at Desmond's number and walk to Philip's, one reason at a time. This is
called a *bridge*. Here it is as a form. Each column in the middle is one small
query. The same form is at the top of `3-decision.md`, so that you can fill it in:

| Month | Desmond's sales | minus: billed later | plus: ordered earlier | plus: delivery charges | Philip's sales |
|---|---:|---:|---:|---:|---:|
| July | | | | | |
| August | | | | | |
| September | | | | | |

- **`2a-billed-later.sql`: billed later.** The orders that were placed in this month
  and got their bill in a later month. Desmond has them in this month, and Philip
  does not. Goods only. The month is the month of the **order**.
- **`2b-ordered-earlier.sql`: ordered earlier.** The orders that got their bill in
  this month and were placed in an earlier month. Philip has them in this month, and
  Desmond does not. Goods only. The month is the month of the **bill**.
- **`2c-delivery-charges.sql`: delivery charges.** The delivery charges on all the
  bills of this month. Philip has them, and Desmond never does.

Each query gives two columns: the month and the amount.

**Check it yourself.**

- Order `SO-230280` was placed on 25 August and billed on 3 September. In which
  line of 2a must it be, and in which line of 2b?
- An order that leaves one month has to arrive in another. Compare August in 2a with
  September in 2b.
- Fill in the form in `3-decision.md`. Does every line end at Philip's number, to the
  cent?

### Step 3: decide

File: `3-decision.md`. No SQL this time. Below the form you write what you will say on
the 27th: one sentence for each number that says exactly what it counts, and a few
sentences for Marian on what to do from now on.

When two numbers with the same name are different, there are three possible reasons:

| The reason | What you do |
|---|---|
| They count the same thing in the same way, but one has rows in it that the other leaves out | Keep one number, and say which filter is on |
| They count on another day, or another amount, or another thing | They are two numbers. Give each a name of its own |
| One of them has a mistake in it | Mend it |

Which one is it for each column of your bridge? Is there a `WHERE` that turns
Desmond's number into Philip's?

And there is one more. After the meeting Corinne Abbate, a sales lead, came to your
desk. For September Corinne has $819,975.50, and that is not Desmond's number and not
Philip's. Corinne counts like Desmond, but the cancelled orders are still in it. Which
reason is that?

There is more than one good answer to Marian's question. Pick one that you can
explain.

### Step 4: build it once

File: `4-sales-report.sql`. The report for both of them. One line for each month:
the month, Desmond's number, the three amounts of the bridge, and Philip's number. July
to September is enough for now. Give the two numbers the names you chose in step 3: any
names will do, as long as nobody can take one for the other.

You have all the parts already. Put them together.

**Check it yourself.** Add one more column: Desmond's number, minus billed later, plus
ordered earlier, plus delivery charges, minus Philip's number. It must be 0 in every
line. You can leave it in the report.

## About the check

It looks at the five queries, says what is right and what is not, and does not show the
answer. The order and the names of the columns make no difference. Only in step 4 the two
numbers must not have the same name. To check one file alone, put its path after the `03`.

It does not read `3-decision.md`. When you are done, compare yours with the one in
`solution.md`. That one comes with the best reasons against it.

Stuck? The hints are in `hints/`, about one for each query: 1 for step 1, 2 to 4 for
step 2, 5 for step 3 and 6 for step 4.

## If you want more

Do it again without the form, for October to December 2026. Two of the months
work as before. In the third, something is left over. Find out what it is, and give it
a column with a name. The check does not look at this one. The answer is at the end
of `solution.md`.
