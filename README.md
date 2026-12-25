# fabulexa_complex_queries

**New here, or new to SQL at work? Start with [Cascade Coffee Supply](exercises/cascade/README.md).**

Learning and teaching tool to help understand, improve and reverse engineer complex 
SQL queries. This repo is intended as a learning tool, but also for those who want to 
create tutorials/vidoes/posts. If you create one, let me know and I will add a link to this 
README. 

Issues and PRs are always welcome. 

**A note on Fabulexa**: Fabulexa is a data-simulation tool that embeds a story into datasets. It has
consumed my non-working life for a year now. That repo is not public, but [Fabulexa Forge](https://github.com/leogodin217/fabulexa_forge)
is. Fabulexa creates the raw data. Forge shapes it the way you want. Source, dimensional or streaming, plus
a few batteries included.

* Additional datasets in other domains useful for teaching different types of lessons. 
* Incremental exports for practicing ETL and changing data
* Corruption library for introducing data-quality issues
* Kafka streaming and a demo mixer board to introduce lag on the producer and consumer side
* Other goodies I can't think of right now.  

## Data

Each dataset is a finished DuckDB warehouse published as a release asset of
this repo and fetched by a one-line setup script. Cascade is the database of a wholesaler of coffee
equipment, with about sixty people. Saas-billing contains a data warehouse for a 
fictional SaaS company. NHS represents a National Health Services of England Trust (or hospital if you live elsewhere). The data should look realistic enough.



## Exercises

[Cascade Coffee Supply](exercises/cascade/README.md): **the place to start.** These are for you if you know
`SELECT`, `JOIN` and `GROUP BY` from tutorials and want to try the work as it is in a company: a message from
somebody who needs a number, and a database you have not seen before. There are hints, and a check that tells you
in plain words what is right and what is not. The other two sets are harder.

[SaaS Billing](exercises/saas-billing/README.md). This one is tough. 
These are tough. Tough enough that I created the dataset and it is still confusing. That tough. 
They are designed to allow practicing something we'll all encounter. Complex queries that are 
difficult to figure out. In particular, I asked Claude to write the most bad-practice filled, obtuse, 
difficult-to-understand queries and Claude came through. Your goal is to understand them and make them 
more readable. I suspect it would have taken days or weeks to do the advanced version early in my career. 

At this time, there are no data-quality issues. The data is good. You have enough to worry about without
having to figure out why price-tier 1 and two have overlapping dates (Yes, I've seen that before). That 
being said, it wouldn't be difficult to introduce those types of errors if anyone is interested. 

[NHS](exercises/nhs/README.md): These start as a complex-but-well-written query. Each exercises introduces a bug
you must fix. ticket.md has about as many details as you'd expect. Something is wrong. Fix it! Real world stuff.
As you work through these, you should learn more and more about the data warehouse and that's the point. We 
usually work within a data warehouse and learn it over time. Hopefully, you get that feeling with these. 

**Highly Recommended**: Use [Dbeaver](https://dbeaver.io/) or some other tool with syntax highlighting, formatting
etc. 

To use the grader scripts, you'll need [DuckDB CLI](https://duckdb.org/docs/installation/) in your PATH
(1.3 or newer — older releases run these queries an order of magnitude slowerand can run out 
of memory on the advanced tier). Feel free to roll your own solution. Maybe create views out of 
the queries and create your own comparison query. It's your learning journey. Own it! 



```
datasets/<name>/      README.md (data dictionary + spec) · setup.sh / setup.bat · PROVENANCE.md
exercises/cascade/    README.md (start here) · NN-*/ (ticket.md + my_query.sql or a file for each step + hints/ + solution.md) · checks/ (used by the check; holds the answers)
exercises/saas-billing/      README.md · CONVENTIONS.md · <tier>/reference.sql · <tier>/inherited.sql · NN-*/ (ticket.md + query.sql + solution.md)
exercises/saas-billing/personas/   manager.md · finance.md · data-engineer.md · examples.md (ask-a-colleague prompts)
exercises/nhs/        README.md · spec.md · reference/performance_pack.sql · check.sql · NN-*/ (ticket.md + query.sql + solution)
scripts/              run.sh / run.bat · check.sh / check.bat (tier grader) · check-pack.sh / check-pack.bat (pack grader) · check-answer.sh / check-answer.bat (cascade)
```

### But Wait, There's More!

Don't feel like you have to do these exercises as is. Using the docs to generate your own SaaS billing queries is a great
exercise in itself. Feel free to break things and fix them. Optimize for performance. Load the data into something other 
than DuckDB. 

If you are teaching or writing, introducing your own logic errors in the queries would be useful. Maybe adding
more override tables. If you want to teach/practice ETL, head on over to [Fabulexa Forge](https://github.com/leogodin217/fabulexa_forge)
and use incremental export or introduce data-quality problems. 

In short, this isn't a product. It is a resource with an ecosystem of resources to help you teach, learn or practice. 

## Quick start

The first exercise, for newer learners:

```bash
datasets/cascade/setup.sh                            # downloads warehouse.duckdb (~33 MB) and verifies it
# read exercises/cascade/01-the-sales-review/ticket.md and write your query in my_query.sql beside it
scripts/check-answer.sh cascade 01                   # says what is right and what is not
```

The billing exercises:

```bash
datasets/saas-billing/setup.sh                       # downloads warehouse.duckdb (~60 MB) and verifies it
scripts/run.sh   saas-billing exercises/saas-billing/beginner/inherited.sql
scripts/check.sh saas-billing beginner exercises/saas-billing/beginner/my_query.sql  # EQUAL / DIFFERENT, exit 0 only on EQUAL
```

Windows: `setup.bat`, `run.bat`, `check.bat`, `check-answer.bat` — same arguments use \ instead of / in the paths.

## Datasets

| Name | What it is | Tracks |
|---|---|---|
| [`cascade`](datasets/cascade/README.md#tables) | A coffee equipment wholesaler over fifteen months: customers, orders, deliveries, bills, repairs and staff, in 56 tables | [exercises for newer learners](exercises/cascade/README.md), the place to start |
| [`saas-billing`](datasets/saas-billing/README.md) | A B2B SaaS vendor's billing warehouse over five years — accounts, seats, a metered usage firehose, tier ladders, promotions, commits and credits; the facts of a monthly invoice, never the invoice itself | [billing query exercises](exercises/saas-billing/README.md), three tiers |
| [`nhs`](datasets/nhs/README.md) | An acute NHS hospital trust over three years — A&E, inpatient wards, outpatient clinics, diagnostics, cancer and surgical pathways, with an SCD-2 patient dimension and a calibrated NHS metric catalog (4-hour standard, cancer waits, DM01, readmissions, occupancy, tariff income, IMD inequality gradients) | [performance-pack maintenance exercises](exercises/nhs/README.md), 10 tickets |

Warehouses are produced by [fabulexa-forge](https://github.com/leogodin217/fabulexa_forge)
from simulated base-layer exports; each dataset's `PROVENANCE.md` records the
source archive, producer version and digests so it can be regenerated.

## Ask a colleague

The saas-billing track ships three persona files under
`exercises/saas-billing/personas/` (the other two tracks have none yet). Paste
one into any LLM as its system prompt and it answers as a person at the
company: a customer success director who knows the deals, a billing analyst
who knows the numbers, or an analytics engineer who knows the warehouse. Each
knows only their own domain and sends you to a colleague for the rest; none of
them will write SQL. `examples.md` alongside them works the rules by hand in
tables for made-up accounts. See the [personas README](exercises/saas-billing/personas/README.md).

Note from human: This is just something I'm experimenting with. In the real world, we have people to ask. 
Maybe this will mimic that enough to be useful. 

## Grading

Cascade has a check of its own, `scripts/check-answer.sh`. It says in plain words what is right in your
report and what is not. The names, order and types of your columns are up to you.

The other two sets are strict. `scripts/check.sh <dataset> <tier> <candidate.sql>` runs the tier's reference
and the candidate as temp tables over the read-only warehouse, then compares
column names, types and order, and the multiset of rows (`EXCEPT ALL` both
ways). `scripts/check-pack.sh` compares the rows of two NHS queries in the same way.
Exact equality is the bar; the conventions file of each track (`spec.md` for NHS)
says which side of every ambiguity the reference takes, so a `DIFFERENT` verdict
is always attributable.

## Use of LLMs
This repo is 99% written by Claude. I usually do a lot of editing and guidance on these projects
but this one came out pretty good right from the start. I'd rather spend my time doing the exercises
to get some practice in and improving Fabulexa to allow more tools for those who want to teach/practice
data skills. 