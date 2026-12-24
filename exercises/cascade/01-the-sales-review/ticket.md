# 01: The sales review

**From:** Desmond Achterberg, Sales director

**Date:** Monday, 4 January 2027

> Hi, and welcome to Cascade!
>
> On Thursday the 14th the sales team sits down together to look back at last
> year, one quarter at a time. For the third quarter, July to September 2026, I
> have no report yet. Can you make me one?
>
> I would like to see what each rep sold, month by month, with the name of the
> territory next to the name of the rep. One line for each rep and month is
> fine. One line for each rep, with a column for each month, is fine too. Reps
> who sold nothing in the quarter can stay out.
>
> How to count:
>
> - An order counts on the day it was placed.
> - Leave out the orders that were cancelled. All the others count.
> - Goods only, please, without the delivery charges.
> - A few orders have no rep. Keep them together as "No rep", so that the
>   report adds up to everything we sold. They need no territory.
>
> In dollars, please. If you round, round at the end.
>
> Could I have it by Tuesday the 12th? Then there is time to look at it before
> the meeting. Thank you!
>
> Desmond

("Rep" is short for sales representative: a person who sells to customers.)

## The tables

The warehouse has 56 tables. You need five of them at most.

| Table | One row for each | Columns to know |
|---|---|---|
| [`dim_order`](../../../datasets/cascade/README.md#dim_order) | order | `order_id`, `account_id`, `sales_rep_id`, `placed_at`, `status`, `amount_cents` (the goods), `delivery_charge_cents` |
| [`dim_account`](../../../datasets/cascade/README.md#dim_account) | customer | `account_id`, `name`, `city_id`, `sales_rep_id` |
| [`dim_employee`](../../../datasets/cascade/README.md#dim_employee) | person who works or worked at Cascade | `employee_id`, `name`, `territory_id`, `hired_at`, `left_at` |
| [`dim_city`](../../../datasets/cascade/README.md#dim_city) | city | `city_id`, `name`, `territory_id` |
| [`dim_territory`](../../../datasets/cascade/README.md#dim_territory) | sales territory | `territory_id`, `name` |

- A `sales_rep_id` is the `employee_id` of a rep. Every other `_id` has the
  same name in both tables.
- `_cents` is money in whole cents: `10950` is $109.50.
- `placed_at` is a day with a time.
- There are two ways to the territory: from the rep, or from the city of the
  customer. For every order that has a rep they give the same.

Each table name is a link to the meaning of its columns. Look a column up there
when you are not sure what it holds. If the links do not work where you read
this, open `datasets/cascade/README.md` and search for `### dim_order`. You do
not have to read the rest of that page.

## Do it in two steps

1. **The whole quarter.** One line for each rep: name, territory, sales.
2. **The months.** Split each line into July, August and September.

Write your query in `my_query.sql`. To see what it gives, from the top folder
of the repo:

```bash
scripts/run.sh cascade exercises/cascade/01-the-sales-review/my_query.sql
```

## Check it yourself

Do this first, before you run any check. It takes three small queries on
`dim_order` alone, each with the same `WHERE` as your report. Type them in
DuckDB, or run them from a file of your own with `scripts/run.sh`.

- **Is the whole quarter in it?** Look up the first and the last `placed_at`
  that are left. The first must be in the early morning of 1 July, the
  last in the evening of 30 September.
- **Are the cancelled orders gone?** List the different values of `status` that
  are left. None of them may be about cancelling.
- **Does it add up?** Add up the goods. You get one number. All the lines of
  your report together must give the same number. If they do not, a join has
  lost orders or counted some of them twice. To add up the lines, put your
  report in brackets, without its semicolon:
  `select sum(sales) from ( ... ) as report;`

Then read the report once more, line by line, as if you were Desmond, who knows
these people. If a line looks odd, look it up before you send it.

## Then run the check

```bash
scripts/check-answer.sh cascade 01
```

It says what is right and what is not, and does not show the answer. You can
run it after step 1 too: it then compares the whole quarter. The names of your
columns, their order, the order of the lines and a semicolon at the end make
no difference.

Stuck? The hints are in `hints/`. Open them one at a time, from 1. When you are
done, read `solution.md`.
