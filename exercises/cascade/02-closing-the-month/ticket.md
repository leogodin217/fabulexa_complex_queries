# 02: Closing the month

**From:** Philip Varga, Finance controller

**Date:** Tuesday, 5 January 2027

> Hello,
>
> On Monday the 18th our accountant comes in to check our accounts with me.
> Before then I want to close three months: July, August and September 2026. Most
> of those bills have been paid by now. I need to see how much is still open, and
> that nothing got lost on the way.
>
> Can you make me a report with one line for each month, and these amounts:
>
> - **Sales:** everything we billed in that month. Take the whole bill, with the
>   delivery charge on it.
> - **Credited:** what we took off those bills with credit notes, because goods
>   came back, for example.
> - **Paid:** what the customers paid on those bills.
> - **Still owed:** the balance that is open on those bills now.
>
> The month is always the month of the bill, by the day it was issued. If we sent
> a bill in September and the customer paid it in November, that payment belongs
> on the September line. The same goes for a credit note.
>
> A line has to add up: sales minus credited minus paid must be what is still
> owed. If a line does not add up, please find out which bills cause it and
> what happened to them. Give that amount a column of its own, so that the line
> does add up, and write me a sentence or two about it. The accountant will ask.
>
> In dollars, please. If you round, round at the end.
>
> I would like to have it by Wednesday the 13th. Thank you.
>
> Philip

(To close a month is to make sure that its amounts are right, and then to leave them
as they are.)

## The tables

The warehouse has 56 tables. You need three of them, and a fourth if you want to
tell Philip the names of customers.

| Table | One row for each | Columns to know |
|---|---|---|
| [`dim_invoice`](../../../datasets/cascade/README.md#dim_invoice) | bill | `invoice_id`, `order_id`, `account_id`, `issued_at`, `amount_cents` (the whole bill), `delivery_charge_cents` (the part of it that is for delivery), `balance_cents` (what is still owed on it), `status` |
| [`fact_credit_note`](../../../datasets/cascade/README.md#fact_credit_note) | credit note | `credit_note_id`, `invoice_id`, `amount_cents`, `issued_at`, `reason` |
| [`fact_payment_application`](../../../datasets/cascade/README.md#fact_payment_application) | payment on a bill | `payment_id`, `invoice_id`, `amount_applied_cents` (how much of the payment went to this bill) |
| [`dim_account`](../../../datasets/cascade/README.md#dim_account) | customer | `account_id`, `name`, `status` |

- An invoice is a bill. The `invoice_id` of a credit note or a payment says which
  bill it is for.
- `_cents` is money in whole cents: `10950` is $109.50.
- `issued_at` is a day with a time.
- The data stops at the end of 31 December 2026. That is "now" in this ticket.

Each table name is a link to the meaning of its columns. Look a column up there
when you are not sure what it holds. If the links do not work where you read
this, open `datasets/cascade/README.md` and search for `### dim_invoice`. You do
not have to read the rest of that page.

## Do it in two steps

1. **The four amounts.** One line for each month: the month, sales, credited,
   paid, still owed.
2. **The lines that do not add up.** Find the bills behind them, and see what
   happened to them. Add a fifth column for that amount, with
   a name that fits. Write your sentences for Philip at the
   top of `my_query.sql`, each line with `--` in front of it.

Write your query in `my_query.sql`. To see what it gives, from the top folder of
the repo:

```bash
scripts/run.sh cascade exercises/cascade/02-closing-the-month/my_query.sql
```

## Check it yourself

Do this first, before you run any check. Type the small queries in DuckDB, or run
them from a file of your own with `scripts/run.sh`.

- **Are they the right bills?** Look up the first and the last `issued_at` that
  your `WHERE` lets through. The first must be in the morning of 1 July 2026, the
  last in the afternoon of 30 September 2026.
- **Are the sales right?** Take one month, and add up its bills in `dim_invoice`
  alone, without any join. You must get the sales on that line of your report.
  If you do not, take the other tables out of your report, and put them back one
  at a time.
- **Does each line add up?** Take sales minus credited minus paid minus still owed. After step 1, whatever is left over must come from bills that you can
  point at. After step 2, nothing may be left over.

Then read the report once more as if you were Philip. Which month is not finished
yet? Is there an amount you could not explain to the accountant?

## Then run the check

```bash
scripts/check-answer.sh cascade 02
```

It says what is right and what is not, and does not show the answer. You can run
it after step 1 too: it looks at each of the four amounts by itself. The names of
your columns, their order, the order of the lines and a semicolon at the end make
no difference. It does not read your sentences for Philip.

Stuck? The hints are in `hints/`. Open them one at a time, from 1, or go straight
to the one the check names. When you are done, read `solution.md`.
