-- STOP: this file is part of the check, and it contains the answer.
-- If you are doing the exercise, close it and open the hints instead.
--
-- scripts/check-answer.sh (and .bat) run your query, write the result to a file
-- with one JSON object per row, set the variable answer_file and then run this.
-- It reads the result, works out which column is which, compares it with the
-- expected report and prints what is right and what is not, in plain words.
-- The last line begins with "All right." only when everything is right.
--
-- What it does on purpose:
--   * column names, column order, extra columns, types and row order are free;
--   * the month may be written in any usual way: 7, July, 2026-07, 2026-07-01;
--   * dollars or cents, with or without rounding at the end, also as text ($1,234);
--   * what was credited, paid or written off may have a minus sign;
--   * total lines are left out;
--   * four right amounts are step 1; the fifth column is step 2, and an extra column
--     is taken for it only when its name or its amounts say so;
--   * it never prints an expected amount, and never says why sales are too high.
.mode list
.headers off

------------------------------------------------------------------ expected
create temp table bill as
select
    i.invoice_id,
    year(i.issued_at) = 2026                                as is_2026,
    month(i.issued_at)                                      as mon,
    i.issued_at >= timestamp '2026-09-30'                   as is_last_day,
    i.status = 'written_off'                                as is_written_off,
    i.amount_cents, i.delivery_charge_cents, i.balance_cents,
    coalesce(p.n, 0)                                        as np,
    coalesce(p.cents, 0)                                    as paid_cents,
    coalesce(c.n, 0)                                        as nc,
    coalesce(c.cents, 0)                                    as credited_cents
from dim_invoice i
left join (select invoice_id, count(*) as n, sum(amount_applied_cents) as cents
           from fact_payment_application group by invoice_id) p on p.invoice_id = i.invoice_id
left join (select invoice_id, count(*) as n, sum(amount_cents) as cents
           from fact_credit_note group by invoice_id) c on c.invoice_id = i.invoice_id
where month(i.issued_at) in (7, 8, 9);

create temp table month_name as
select * from (values (7, 'July'), (8, 'August'), (9, 'September')) t(mon, long);

create temp table measure as
select * from (values
    (1, 'sales',    'Sales'),
    (2, 'credited', 'Credited'),
    (3, 'paid',     'Paid'),
    (4, 'owed',     'Still owed'),
    (5, 'gone',     'The column that makes the lines add up')
) t(ord, measure, label);

create temp table expected as
with m as (
    select mon,
           sum(amount_cents)                                                       as sales,
           sum(credited_cents)                                                     as credited,
           sum(paid_cents)                                                         as paid,
           sum(balance_cents)                                                      as owed,
           sum(amount_cents - credited_cents - paid_cents - balance_cents)         as gone,
           count(*) filter (where amount_cents % 100 <> 0)                         as odd_bills
    from bill where is_2026 group by mon
)
select mon, measure, cents / 100.0 as dollars, 1 + 0.5 * odd_bills as rounding
from (unpivot m on sales, credited, paid, owed, gone into name measure value cents);

-- What an amount becomes when one or more of the ticket's rules is missed.
-- n is how often a bill stands in the result of the joins.
create temp table joined as
select b.*, s.shape, s.loses,
       case s.shape
           when 'plain'        then 1
           when 'both'         then greatest(np, 1) * greatest(nc, 1)
           when 'payments'     then greatest(np, 1)
           when 'credits'      then greatest(nc, 1)
           when 'both_in'      then np * nc
           when 'payments_in'  then np
           when 'credits_in'   then nc
           when 'pay_in_cr'    then np * greatest(nc, 1)
           when 'cr_in_pay'    then nc * greatest(np, 1)
           when 'only_paid'    then (np > 0)::int
           when 'only_credited' then (nc > 0)::int
           when 'only_with_both' then (np > 0 and nc > 0)::int
       end as n
from bill b,
     (values ('plain', false), ('both', false), ('payments', false), ('credits', false),
             ('both_in', true), ('payments_in', true), ('credits_in', true), ('pay_in_cr', true),
             ('cr_in_pay', true), ('only_paid', true), ('only_credited', true), ('only_with_both', true)) s(shape, loses);

create temp table slip as
with v as (
    select j.mon, j.shape, j.loses, d.delivery, l.without_last_day, w.without_written_off, y.with_2025,
           sum(n * (amount_cents + d.delivery * delivery_charge_cents)) / 100.0                                as sales,
           sum(case when shape like 'only%' or shape = 'plain' then n else n / greatest(nc, 1) end * credited_cents) / 100.0 as credited,
           sum(case when shape like 'only%' or shape = 'plain' then n else n / greatest(np, 1) end * paid_cents) / 100.0     as paid,
           sum(n * balance_cents) / 100.0                                                                      as owed
    from joined j,
         (values (0), (1), (-1))    d(delivery),
         (values (false), (true))   l(without_last_day),
         (values (false), (true))   w(without_written_off),
         (values (false), (true))   y(with_2025)
    where not (l.without_last_day and j.is_last_day and j.is_2026)
      and not (w.without_written_off and j.is_written_off)
      and (y.with_2025 or j.is_2026)
    group by all
)
select dense_rank() over (order by shape, delivery, without_last_day, without_written_off, with_2025) as slip_id,
       (shape <> 'plain')::int + (delivery <> 0)::int + without_last_day::int + without_written_off::int + with_2025::int as n_flags,
       mon, shape, loses, delivery, without_last_day, without_written_off, with_2025, false as own_date,
       measure, dollars
from (unpivot v on sales, credited, paid, owed into name measure value dollars);

-- Credit notes and payments put in the month in which they came, not the month of the bill.
insert into slip
select 100000 + k, 1, mon, 'plain', false, 0, false, false, false, true, measure, sum(cents) / 100.0
from (
    select 1 as k, 'credited' as measure, month(issued_at) as mon, amount_cents as cents
    from fact_credit_note where year(issued_at) = 2026
    union all
    select 2, 'credited', month(c.issued_at), c.amount_cents
    from fact_credit_note c join bill b on b.invoice_id = c.invoice_id where b.is_2026 and year(c.issued_at) = 2026
    union all
    select 3, 'paid', month(p.received_at), a.amount_applied_cents
    from fact_payment_application a join dim_payment p on p.payment_id = a.payment_id where year(p.received_at) = 2026
    union all
    select 4, 'paid', month(p.received_at), a.amount_applied_cents
    from fact_payment_application a join dim_payment p on p.payment_id = a.payment_id
    join bill b on b.invoice_id = a.invoice_id where b.is_2026 and year(p.received_at) = 2026
    union all
    select 5, 'paid', month(p.posted_at), a.amount_applied_cents
    from fact_payment_application a join dim_payment p on p.payment_id = a.payment_id where year(p.posted_at) = 2026
)
where mon in (7, 8, 9)
group by k, measure, mon;

-- sum(distinct ...): equal amounts counted once.
insert into slip
select 300000, 1, mon, 'distinct', true, 0, false, false, false, false, measure, cents / 100.0
from (
    select 'sales' as measure, month(issued_at) as mon, sum(distinct amount_cents) as cents
    from dim_invoice where issued_at >= timestamp '2026-07-01' and issued_at < timestamp '2026-10-01' group by 2
    union all
    select 'paid', month(i.issued_at), sum(distinct a.amount_applied_cents)
    from fact_payment_application a join dim_invoice i on i.invoice_id = a.invoice_id
    where i.issued_at >= timestamp '2026-07-01' and i.issued_at < timestamp '2026-10-01' group by 2
    union all
    select 'credited', month(i.issued_at), sum(distinct c.amount_cents)
    from fact_credit_note c join dim_invoice i on i.invoice_id = c.invoice_id
    where i.issued_at >= timestamp '2026-07-01' and i.issued_at < timestamp '2026-10-01' group by 2
);

-- The month in which the bill is due, not the month of the bill.
insert into slip
select 200000, 1, mon, 'due', false, 0, false, false, false, false, measure, cents / 100.0
from (unpivot (
    select month(i.due_at) as mon,
           sum(b.amount_cents) as sales, sum(b.credited_cents) as credited, sum(b.paid_cents) as paid, sum(b.balance_cents) as owed
    from (select i.invoice_id, i.amount_cents, i.balance_cents,
                 coalesce((select sum(amount_applied_cents) from fact_payment_application p where p.invoice_id = i.invoice_id), 0) as paid_cents,
                 coalesce((select sum(amount_cents) from fact_credit_note c where c.invoice_id = i.invoice_id), 0) as credited_cents
          from dim_invoice i) b
    join dim_invoice i on i.invoice_id = b.invoice_id
    where i.due_at >= timestamp '2026-07-01' and i.due_at < timestamp '2026-10-01'
    group by month(i.due_at)
) on sales, credited, paid, owed into name measure value cents);

-- The bills that do not add up: the whole bill in place of what was left on it.
create temp table whole_bill as
select mon, sum(amount_cents) / 100.0 as dollars from bill where is_2026 and is_written_off group by mon;

------------------------------------------------------------------ the answer, cell by cell
create temp table answer_row as
select row_number() over () as rn, json
from read_ndjson_objects(getvariable('answer_file'));

create temp table cell as
select
    r.rn, c.pos, c.key as col, trim(c.txt) as txt, lower(trim(c.txt)) as low,
    try_cast(regexp_replace(c.txt, '[$,\s]', '', 'g') as double) as num
from answer_row r,
     lateral (select row_number() over (order by id) as pos, key, value ->> '$' as txt from json_each(r.json)) c;

create temp table shape as
select
    (select count(*) from answer_row) as n_rows,
    (select count(distinct cols) from
        (select rn, string_agg(col, '|' order by pos) as cols from cell group by rn)) as n_layouts;

-- A month written as 7, 07, 2026-07, 2026-07-01, 202607, 26-07, Jul, July 2026 ...
create temp macro year_of(t) as try_cast(regexp_extract(t, '20\d\d') as integer);
create temp macro month_of(t) as
    case
        when t like '%total%' or t like '%quarter%' then null
        when regexp_matches(t, '(^|[^a-z])(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)')
            then list_position(['jan','feb','mar','apr','may','jun','jul','aug','sep','oct','nov','dec'],
                               regexp_extract(t, '(^|[^a-z])(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)', 2))
        when regexp_matches(t, '^\d{1,2}\.\d{1,2}\.20\d\d') then try_cast(split_part(t, '.', 2) as integer)
        when regexp_matches(t, '^\d{1,2}(\.0+)?$') then try_cast(split_part(t, '.', 1) as integer)
        when regexp_matches(t, '20\d\d|^\d\d[-/]\d\d$')
            then try_cast(regexp_extract(regexp_replace(regexp_replace(t, '20\d\d', ' '), '^26[-/]', ''), '\d+', 0)[1:2] as integer)
    end;

create temp table col as
select
    c.pos,
    any_value(c.col)                                             as name,
    lower(any_value(c.col))                                      as low,
    count(c.txt) = count(c.num) and count(c.txt) > 0             as is_number,
    avg(abs(c.num))                                              as avg_num,
    coalesce(count(c.txt) = count(c.num) and bool_and(c.num between 2020 and 2030 and c.num = floor(c.num)), false) as is_year,
    count(c.txt) filter (where month_of(c.low) between 1 and 12) as n_month,
    count(c.txt) filter (where c.low not like '%total%' and c.low not in ('', 'all')) as n_filled,
    bool_or(month_of(c.low) in (7, 8, 9))                        as has_quarter
from cell c
group by c.pos;

create temp table month_col as
select pos from col
where n_filled > 0 and n_month = n_filled and has_quarter and not is_year
order by regexp_matches(low, 'mon|date|period|issue') desc, pos
limit 1;

-- Which month is each line for? Lines without one are totals.
create temp table month_row as
select r.rn, month_of(c.low) as mon,
       coalesce(year_of(c.low), (select any_value(y.num)::integer from cell y join col k on k.pos = y.pos
                                 where y.rn = r.rn and k.is_year), 2026) as yr
from answer_row r
left join cell c on c.rn = r.rn and c.pos = (select pos from month_col);

-- Which amount does the name of a column speak of? The first that fits counts.
create temp table amount_col as
select pos, name, low,
       case
           when regexp_matches(low, 'writ|wrote|_off|lost|loss|bad_|gone|differ|diff|gap|left_?over|unexplained|not_add|adjust|correct') then 'gone'
           when regexp_matches(low, 'owe|open|balance|outstanding|unpaid|due|remain|still|left')                                    then 'owed'
           when regexp_matches(low, 'credit')                                                                                      then 'credited'
           when regexp_matches(low, 'paid|pay|applied|receiv|collect|cash')                                                        then 'paid'
           when regexp_matches(low, 'sale|sold|bill|invoic|revenue|amount|charged|gross')                                          then 'sales'
       end as says,
       low like '%(%' as is_nameless
from col
where is_number and not is_year
  and pos not in (select pos from month_col)
  and not regexp_matches(low, '(^|_)(id|key|year|quarter|n|count|nr)$')
  and not (regexp_matches(low, 'count|cnt|^n$|^n_|num|qty|bills$|invoices$|pct|percent|share') and avg_num < 5000);

create temp table reading as
select a.pos, m.mon, sum(coalesce(c.num, 0)) as amount
from amount_col a
join cell c on c.pos = a.pos
join month_row m on m.rn = c.rn
where m.mon in (7, 8, 9) and m.yr = 2026
group by a.pos, m.mon;

-- First: a column that is right for one of the amounts, in dollars or in cents.
create temp table chosen as
select measure, pos, divisor, true as is_exact
from (
    select e.measure, r.pos, d.divisor
    from reading r
    join expected e on e.mon = r.mon
    cross join (values (1), (100)) d(divisor)
    group by e.measure, r.pos, d.divisor
    having bool_and(abs((case when e.measure = 'owed' then r.amount else abs(r.amount) end) / d.divisor - e.dollars) <= 1)
)
qualify row_number() over (partition by measure order by divisor, pos) = 1
    and row_number() over (partition by pos order by measure = 'gone', divisor) = 1;

-- Dollars or cents, for all the others: the largest column tells.
create temp table unit as
select case when max(total) > 10 * (select sum(dollars) from expected where measure = 'sales') then 100 else 1 end as divisor
from (select pos, sum(amount) as total from reading group by pos);

-- Then: by the name.
insert into chosen
select a.says, a.pos, u.divisor, false
from amount_col a, unit u
where a.says is not null
  and a.says not in (select measure from chosen) and a.pos not in (select pos from chosen)
qualify row_number() over (partition by a.says order by a.is_nameless, a.pos) = 1;

-- Last: columns without a name of their own, in the order of the ticket.
insert into chosen
with free_col as (
    select pos, row_number() over (order by pos) as k from amount_col
    where (is_nameless or says is null) and pos not in (select pos from chosen)
), free_measure as (
    select measure, row_number() over (order by ord) as k from measure
    where measure <> 'gone' and measure not in (select measure from chosen)
)
select m.measure, c.pos, u.divisor, false
from free_measure m join free_col c on c.k = m.k, unit u;

-- A column without a telling name that has the whole amount of the written-off bills is a try at the fifth.
insert into chosen
select 'gone', r.pos, d.divisor, false
from reading r
join whole_bill w on w.mon = r.mon
cross join (values (1), (100)) d(divisor)
where r.pos not in (select pos from chosen) and 'gone' not in (select measure from chosen)
group by r.pos, d.divisor
having bool_and(abs(abs(r.amount) / d.divisor - w.dollars) <= 1)
order by r.pos limit 1;

create temp table answer as
select c.measure, r.mon,
       case when c.measure = 'owed' then r.amount else abs(r.amount) end / c.divisor as dollars
from chosen c join reading r on r.pos = c.pos;

------------------------------------------------------------------ compare
create temp table diff as
select a.measure, a.mon, a.dollars, e.dollars as wanted, a.dollars - e.dollars as off,
       abs(a.dollars - e.dollars) <= 1 as same,
       abs(a.dollars - e.dollars) <= e.rounding as near
from answer a join expected e on e.measure = a.measure and e.mon = a.mon;

create temp macro months_in_words(l) as
    case len(l) when 1 then l[1] when 2 then l[1] || ' and ' || l[2] when 3 then 'all three months' end;

create temp table result as
select m.ord, m.measure, m.label,
       count(d.mon) > 0                                    as is_there,
       coalesce(bool_and(d.same), false)                   as is_right,
       coalesce(bool_and(d.near), false)                   as is_near,
       sum(d.off)                                          as off,
       months_in_words(list(n.long order by n.mon) filter (where not d.same and d.off > 0)) as high_in,
       months_in_words(list(n.long order by n.mon) filter (where not d.same and d.off < 0)) as low_in
from measure m
left join diff d on d.measure = m.measure
left join month_name n on n.mon = d.mon
group by m.ord, m.measure, m.label;

-- The one slip, or the few together, that explain an amount in every month.
create temp table found_slip as
with fits as (
    select a.measure, s.slip_id, any_value(s.n_flags) as n_flags, any_value(s.shape) as shape, any_value(s.loses) as loses,
           any_value(s.delivery) as delivery, any_value(s.without_last_day) as without_last_day,
           any_value(s.without_written_off) as without_written_off, any_value(s.with_2025) as with_2025,
           any_value(s.own_date) as own_date
    from answer a
    join result r on r.measure = a.measure and not r.is_right
    join slip s on s.measure = a.measure and s.mon = a.mon
    group by a.measure, s.slip_id
    having bool_and(abs(a.dollars - s.dollars) <= 1)
)
select * from fits
-- the day it is due explains the other amounts only when it explains the sales
where shape <> 'due' or exists (from fits f where f.measure = 'sales' and f.shape = 'due')
qualify row_number() over (partition by measure order by n_flags, shape <> 'due', slip_id) = 1;

create temp table fact as
select
    s.n_rows, s.n_layouts,
    (select count(*) from month_col)                                        as n_month_cols,
    (select count(*) from amount_col)                                       as n_amount_cols,
    (select count(*) from month_row where mon is null)                      as n_total_rows,
    (select count(*) from month_row where mon is not null and (mon not in (7, 8, 9) or yr <> 2026)) as n_other_months,
    (select count(distinct mon) from month_row where mon in (7, 8, 9) and yr = 2026)                as n_months,
    exists (select 1 from month_row where mon in (7, 8, 9) and yr = 2026 group by mon having count(*) > 1) as has_repeated,
    (select bool_and(is_right) from result where measure <> 'gone')         as four_right,
    (select is_right from result where measure = 'gone')                    as fifth_right,
    (select is_there from result where measure = 'gone')                    as fifth_there,
    (select bool_or(divisor = 100) from chosen)                             as in_cents,
    -- columns that carry each other's names
    exists (select 1 from chosen c1 join amount_col a1 on a1.pos = c1.pos
            join chosen c2 on c2.measure = a1.says join amount_col a2 on a2.pos = c2.pos
            where c1.is_exact and c2.is_exact and a1.says <> c1.measure and a2.says <> c2.measure
              and not a1.is_nameless and not a2.is_nameless)                as is_swapped,
    (select count(distinct divisor) > 1 from chosen where is_exact)         as is_mixed,
    (select sum(abs(dollars)) = 0 from answer where measure = 'gone')       as fifth_is_empty,
    -- still owed worked out from the other three columns of the report
    (select count(*) > 0 and bool_and(abs(o.dollars - (s1.dollars - c.dollars - p.dollars)) <= 1)
     from answer o join answer s1 on s1.mon = o.mon and s1.measure = 'sales'
     join answer c on c.mon = o.mon and c.measure = 'credited'
     join answer p on p.mon = o.mon and p.measure = 'paid'
     where o.measure = 'owed')                                              as owed_is_worked_out,
    (select count(*) > 0 and bool_and(abs(a.dollars - w.dollars) <= 1)
     from answer a join whole_bill w on w.mon = a.mon where a.measure = 'gone') as fifth_is_whole_bill
from shape s;

-- One line for each month and each amount, with the name of the amount in a column.
create temp table is_tall as
select exists (
    select 1 from cell c join col k on k.pos = c.pos
    where not k.is_number and c.pos not in (select pos from month_col)
    group by c.pos
    having bool_or(c.low like '%credit%') and bool_or(regexp_matches(c.low, 'paid|pay'))
       and count(distinct c.low) between 3 and 6 and count(*) = 3 * count(distinct c.low)) as yes;

create temp table verdict as
select f.*, not (select yes from is_tall) and n_rows > 0 and n_layouts = 1 and n_month_cols > 0 and n_months > 0 and n_amount_cols > 0 as readable
from fact f;

create temp table line (ord double, txt varchar);

-- Could the result be read at all?
insert into line
select 1, 'Your query runs, but it gives no rows. If my_query.sql is still empty, write your query in it and save the file. If it is not, look at your WHERE: something in it lets nothing through.'
from verdict where n_rows = 0
union all
select 1, 'There is more than one query in the file, or its rows have different columns. Keep only the query that makes the report, and check again.'
from verdict where n_rows > 0 and n_layouts > 1
union all
select 2, case when n_rows = 1 then 'I see one line, and no month on it. The ticket asks for one line for each month, with the month in a column.'
               else 'I see no column with the months July, August and September 2026. The ticket asks for one line for each month, with the month in a column: 7, July or 2026-07, for example.' end
from verdict where n_rows > 0 and n_layouts = 1 and (n_month_cols = 0 or n_months = 0)
union all
select 3, 'I see no column with amounts that I can read. Plain numbers are best.'
from verdict where n_rows > 0 and n_layouts = 1 and n_month_cols > 0 and n_months > 0 and n_amount_cols = 0
union all
select 4, 'I see a line of its own for each amount. The ticket asks for one line for each month. Give each amount a column of its own, and check again.'
from verdict where (select yes from is_tall);

-- How the report is built.
insert into line
select 10, '[ok]      There is one line for each month: July, August and September.'
from verdict where readable and n_months = 3 and n_other_months = 0 and not has_repeated
union all
select 11, '[not yet] I see no line for '
        || (select string_agg(long, ' or ' order by mon) from month_name where mon not in (select mon from month_row where mon is not null and yr = 2026)) || '. (hint 2)'
from verdict where readable and n_months < 3
union all
select 12, '[not yet] There are months in the report outside July to September 2026. (hint 2)' from verdict where readable and n_other_months > 0
union all
select 13, '[not yet] A month has more than one line. One is enough: look at what is in your GROUP BY. For now I add the lines of a month together.'
from verdict where readable and has_repeated
union all
select 14, '[note]    I left out ' || n_total_rows || case when n_total_rows = 1 then ' line without a month. I took it for a total.' else ' lines without a month. I took them for totals.' end
from verdict where readable and n_total_rows > 0
union all
select 15, '[note]    Your amounts are in cents. That is fine for this check, but the ticket asks for dollars: divide by 100 before you send it.'
from verdict where readable and in_cents and not is_mixed
union all
select 15, '[not yet] Some amounts are in dollars and some in cents. The ticket asks for dollars: divide each of them by 100.'
from verdict where readable and is_mixed
union all
select 16, '[not yet] Some columns have each other''s name. Look at what each one adds up.'
from verdict where readable and is_swapped;

-- Which column was taken for which amount, where the name does not say it.
insert into line
select 17, '[note]    I took ' || string_agg('"' || case when length(a.name) > 30 then a.name[1:27] || '...' else a.name end || '" for ' || lower(m.label), ', ' order by m.ord) || '.'
from chosen c
join amount_col a on a.pos = c.pos
join measure m on m.measure = c.measure, verdict v
where v.readable and not c.is_exact and c.measure <> 'gone' and a.says is distinct from c.measure
having count(*) > 0;

-- The four amounts of step 1.
insert into line
select 20 + r.ord,
    case
        when not is_there then '[not yet] ' || label || ': I see no column for it.'
        when is_right     then '[ok]      ' || label || ': right' || case when v.n_months = 3 then ' in all three months.' else ' in the months that are there.' end
        else '[not yet] ' || label || ': ' ||
             concat_ws(', and ', 'too high in ' || high_in, 'too low in ' || low_in) || '.'
    end
from result r, verdict v
where v.readable and r.measure <> 'gone';

-- What may be behind a wrong amount.
insert into line
select 20.1 + min(r.ord) + min(k) / 100.0, '          ' || txt                -- the same advice is given once, at the first amount it is for
from (
    select r.*, f.shape, f.loses, f.delivery, f.without_last_day, f.without_written_off, f.with_2025, f.own_date,
           v.owed_is_worked_out, v.n_other_months, f.measure is not null as is_found
    from result r left join found_slip f on f.measure = r.measure, verdict v
    where v.readable and r.is_there and not r.is_right and r.measure <> 'gone'
) r,
lateral (select unnest(advice) as txt, generate_subscripts(advice, 1) as k from (select [
    case when measure = 'owed' and owed_is_worked_out and not is_found
         then 'It is sales minus credited minus paid. The ticket asks for the balance on the bills: dim_invoice has a column for it. (hint 5)' end,
    case when is_found and own_date
         then case when measure = 'paid' then 'The payments are in the month they came in.' else 'The credit notes are in the month they were written.' end
              || ' The ticket asks for the month of the bill. (hint 3)' end,
    case when is_found and shape = 'due'
         then 'This is by the day the bill is due. The ticket asks for the day it was issued. (hint 2)' end,
    case when is_found and with_2025
         then 'There are bills of 2025 in it. Only 2026 counts. (hint 2)' end,
    case when is_found and without_last_day
         then 'The bills of the last day of September are missing. (hint 2)' end,
    case when is_found and without_written_off
         then 'Some bills are missing because of their status. Every bill of the month counts, whatever became of it.' end,
    case when is_found and delivery = 1
         then 'The delivery charge is in it, and then added once more: amount_cents is the whole bill. (hint 2)' end,
    case when is_found and delivery = -1
         then 'The delivery charges are not in it. The ticket asks for the whole bill. (hint 2)' end,
    case when is_found and shape not in ('plain', 'distinct') and loses and off < 0
         then 'Some bills are missing: those without a payment or without a credit note. They count too. (hint 4)' end,
    case when is_found and shape = 'distinct'
         then '`distinct` leaves out every amount that is there already, also when it belongs to another bill. (hint 3)' end,
    case when is_found and shape not in ('plain', 'due', 'distinct') and not (loses and off < 0)
         then case when measure = 'sales'
                   then 'Add up the bills of one month in dim_invoice alone, as the ticket says under "Check it yourself". Then add your other tables one at a time, and watch the number. (hint 3)'
                   else 'Add it up from its own table alone, for the bills of one month. Then add your other tables one at a time, and watch the number. (hint 3)' end end,
    case when not is_found and is_near and measure <> 'owed'
         then 'It is only a few dollars off. This happens when each amount is rounded before they are added up. Add up first, and round last. (hint 2)' end,
    case when not is_found and not (is_near and measure <> 'owed') and not (measure = 'owed' and owed_is_worked_out)
         then case when n_other_months > 0 or (high_in is not null and low_in is not null) then 'Look at the dates first. (hint 2)'
                   when measure = 'paid' and off > 0 then 'What went to a bill is in fact_payment_application: amount_applied_cents. Add that up alone first, for the bills of one month. (hint 3)'
                   else 'Add it up from its own table alone, for the bills of one month. Then add your joins and filters one at a time, and watch the number. (hint '
                        || case when off > 0 then '3' else '4' end || ')' end end
] as advice))
where txt is not null
group by txt;

-- Step 2.
insert into line
select 30, case
        when not four_right and fifth_there then '[not yet] First get the four amounts right. The column that makes the lines add up comes after that.'
        when four_right and not fifth_there then '[not yet] The lines do not all add up yet: sales minus credited minus paid minus still owed. That is step 2 in the ticket. (hint 5, and hint 4 for empty values)'
        when four_right and fifth_right then '[ok]      The fifth amount is right too: every line adds up.'
        when four_right and fifth_is_whole_bill then '[not yet] The fifth amount comes from the right bills, but with it the lines do not add up. Did something come off those bills before? (hint 6)'
        when four_right and fifth_is_empty then '[not yet] Your fifth amount is 0 or empty in every month. A calculation with an empty value in it gives an empty value. (hint 4)'
        when four_right then '[not yet] With your fifth amount the lines do not add up. Go down to single bills, and find those that do not fit. (hint 5)'
    end
from verdict where readable and (four_right or fifth_there);

insert into line
select 90, '' union all
select 91, case
    when readable and four_right and fifth_right and n_months = 3 and n_other_months = 0 and not has_repeated and not is_swapped and not is_mixed
        then 'All right. This is the report the ticket asks for. Can you also say which bills are behind the fifth amount, and what happened to them? If not, find that out first. Then read solution.md.'
    when readable and four_right and not fifth_there and n_months = 3 and n_other_months = 0 and not has_repeated and not is_swapped and not is_mixed
        then 'Step 1 is right. Now go on with step 2, and check again.'
    else 'Not there yet. Change your query, save it and check again.' end
from verdict;

select txt from line where txt is not null order by ord;
