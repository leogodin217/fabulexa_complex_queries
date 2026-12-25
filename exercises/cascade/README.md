# Cascade Coffee Supply: start here

These exercises are for you if you know `SELECT`, `JOIN` and `GROUP BY` from
tutorials, and want to see what the work looks like in a company.

You are the new analyst at **Cascade Coffee Supply** in Portland, Oregon.
Cascade sells coffee machines, parts and paper cups to about 600 cafés,
bakeries, hotels and offices, and repairs the machines it sells. About sixty
people work there. All they do ends up in one database, the *warehouse*: 56
tables, from October 2025 to the end of 2026. The company and its people are
invented.

Nobody knows 56 tables on the first day. Each exercise names the few you need.

| # | Exercise | What you practice |
|---|---|---|
| 01 | [The sales review](01-the-sales-review/ticket.md) | joins, a date filter, `GROUP BY` |
| 02 | [Closing the month](02-closing-the-month/ticket.md) | several tables in one report, and a report that has to add up |
| 03 | [The meeting](03-the-meeting/ticket.md) | small queries that become one report, and a few sentences to go with it |

Do them in this order: each one uses what you learned before. More is coming. All of it will be about this same company, so what you learn
about the tables stays useful.

## Set up, once

1. Install the [DuckDB command line](https://duckdb.org/docs/installation/),
   version 1.3 or newer. `duckdb --version` shows which one you have.
2. Get this repo, and open a terminal in its top folder. Run every command
   from there.
3. Get the data (about 33 MB):

   ```bash
   datasets/cascade/setup.sh
   ```

On Windows, use `\` in place of `/` and `.bat` in place of `.sh`:
`datasets\cascade\setup.bat`.

## Look around

```bash
duckdb -readonly datasets/cascade/warehouse.duckdb
```

Now type a query and end it with a semicolon. These two are good first ones:

```sql
describe dim_order;                -- the columns of a table
select * from dim_order limit 5;   -- a few of its rows
```

What the tables and their columns mean is in the
[data dictionary](../../datasets/cascade/README.md#tables). It is a long page: look
things up in it when you need them, and leave the rest. The first line of its sample
queries names `dimensional.yaml`: that is the warehouse you just downloaded. It names
other files that are not in this repo. You do not need them.

`.quit` takes you out. If you like a window with buttons better, a free tool
such as [DBeaver](https://dbeaver.io/) can open the same file.

## How a ticket works

Every exercise is a folder. Its `ticket.md` is a message from somebody at
Cascade who needs something.

1. **Read the ticket** to the end before you write anything.
2. **Write your query** in `my_query.sql`, in the same folder. The file is there
   and waits for you. See what your query gives:

   ```bash
   scripts/run.sh cascade exercises/cascade/01-the-sales-review/my_query.sql
   ```

3. **Check it yourself.** The ticket says how. Then read your result once as
   the person who asked for it. This is the habit that matters most at work:
   there, nobody has a check to run for you.
4. **Run the check.** It says what is right and what is not. It does not show
   you the answer, so run it as often as you like.

   ```bash
   scripts/check-answer.sh cascade 01
   ```

5. **Stuck?** Open the files in `hints/` one at a time, from 1. Taking a hint
   is part of learning.
6. **Done?** Read `solution.md`, also when the check says all is right.

The folder `checks/` belongs to the check, and its files hold the answers.
Leave it closed.

## If something goes wrong

- **"Could not set lock on file"**: another program has the warehouse open.
  Close the connection there, or open it read-only.
- **"duckdb: command not found"**: DuckDB is not installed, or your terminal
  does not know where it is. Open a new terminal after you install it.
- **An error from DuckDB** shows a piece of your query, with a `^` under the
  place where it stopped. The mistake is there or just before it. The line number
  begins at the first line of the query: a comment above it does not count.
