-- STOP: this file is part of the check, and it contains the answer.
-- If you are doing the exercise, close it and open the hints instead.
--
-- scripts/check-answer.sh (and .bat) run each query of the exercise, write its result
-- to a file with one JSON object per row, set the variables answer_file and step
-- (1, 2a, 2b, 2c or 4: the number in the name of the file) and then run this.
-- It reads the result, works out which column is which, compares it with the
-- expected amounts and prints what is right and what is not, in plain words.
-- The last line begins with "All right." only when everything in this step is right.
--
-- What it does on purpose:
--   * column names, column order, extra columns, types and row order are free;
--     only in step 4 the two sales figures need names that differ;
--   * the month may be written in any usual way: 7, July, 2026-07, 2026-07-01;
--   * dollars or cents, with or without rounding at the end, also as text ($1,234);
--   * the three amounts of the bridge may have a minus sign or not;
--   * total lines are left out;
--   * it never prints an expected amount, and it does not judge the decision of step 3.
.mode list
.headers off

------------------------------------------------------------------ expected
-- Every order with its bill, if it has one.
create temp table pair as
select
    o.order_id, o.placed_at, i.issued_at,
    date_trunc('month', o.placed_at)                as order_month,
    date_trunc('month', i.issued_at)                as bill_month,
    o.status = 'cancelled_before_pick'              as is_cancelled,
    o.sales_rep_id is null                          as is_without_rep,
    o.amount_cents                                  as goods,
    o.delivery_charge_cents                         as order_delivery,
    i.amount_cents                                  as bill,
    i.delivery_charge_cents                         as bill_delivery,
    (select count(*) from fact_payment_application a where a.invoice_id = i.invoice_id) as np,
    (select count(*) from fact_credit_note c where c.invoice_id = i.invoice_id)         as nc
from dim_order o
left join dim_invoice i on i.order_id = o.order_id
where o.placed_at >= timestamp '2026-01-01';

create temp table month_name as
select * from (values (7, 'July'), (8, 'August'), (9, 'September')) t(mon, long);

create temp table measure as
select *, getvariable('step') = '4' or getvariable('step') = step as is_asked
from (values
    (1, 'ordered',  '1',  'Desmond''s number', 1),
    (2, 'later',    '2a', 'Billed later',      2),
    (3, 'earlier',  '2b', 'Ordered earlier',   3),
    (4, 'delivery', '2c', 'Delivery charges',  4),
    (5, 'billed',   '1',  'Philip''s number',  1)
) t(ord, measure, step, label, hint);

-- What an amount is, and what it becomes when a rule is missed. Slip 0 is the right one.
-- Months outside July to September are kept, because a slip can move a line there.
create temp table slip as
with
later_or_earlier as (
    select m.measure, side.other_side, d.with_delivery, c.compare, l.without_last_day, u.with_unbilled,
           month(case when (m.measure = 'later') <> side.other_side then order_month else bill_month end) as mon,
           sum(goods + case when d.with_delivery then order_delivery else 0 end) as cents
    from pair,
         (values ('later'), ('earlier')) m(measure),
         (values (false), (true)) side(other_side),
         (values (false), (true)) d(with_delivery),
         (values ('month'), ('day'), ('none')) c(compare),
         (values (false), (true)) l(without_last_day),
         (values (false), (true)) u(with_unbilled)
    where case when issued_at is null then u.with_unbilled
               when c.compare = 'month' then bill_month > order_month
               when c.compare = 'day'   then issued_at::date > placed_at::date
               else true end
      and not (l.without_last_day and (case when m.measure = 'later' then placed_at else issued_at end)::date = date '2026-09-30')
    group by all
),
ordered as (
    select c.with_cancelled, d.with_delivery, l.without_last_day, r.without_no_rep, b.by_bill,
           month(case when b.by_bill then bill_month else order_month end) as mon,
           sum(goods + case when d.with_delivery then order_delivery else 0 end) as cents
    from pair,
         (values (false), (true)) c(with_cancelled),
         (values (false), (true)) d(with_delivery),
         (values (false), (true)) l(without_last_day),
         (values (false), (true)) r(without_no_rep),
         (values (false), (true)) b(by_bill)
    where (c.with_cancelled or not is_cancelled)
      and not (l.without_last_day and (case when b.by_bill then issued_at else placed_at end)::date = date '2026-09-30')
      and not (r.without_no_rep and is_without_rep)
    group by all
),
billed as (
    select s.shape, d.delivery, l.without_last_day, o.by_order,
           month(case when o.by_order then order_month else bill_month end) as mon,
           sum((bill + d.delivery * bill_delivery)
               * case s.shape when 'plain' then 1 when 'both' then greatest(np, 1) * greatest(nc, 1)
                              when 'payments' then greatest(np, 1) when 'credits' then greatest(nc, 1) end) as cents
    from pair,
         (values ('plain'), ('both'), ('payments'), ('credits')) s(shape),
         (values (0), (1), (-1)) d(delivery),
         (values (false), (true)) l(without_last_day),
         (values (false), (true)) o(by_order)
    where issued_at is not null
      and not (l.without_last_day and (case when o.by_order then placed_at else issued_at end)::date = date '2026-09-30')
    group by all
),
delivery as (
    select k.kind, l.without_last_day,
           month(case when k.kind in ('order', 'order_all') then order_month else bill_month end) as mon,
           sum(case when k.kind = 'whole' then case when bill_delivery > 0 then bill end
                    when k.kind = 'order_all' then order_delivery
                    when k.kind = 'same_month' then case when order_month = bill_month then bill_delivery end
                    when k.kind = 'placed_inside' then case when order_month >= date '2026-07-01' then bill_delivery end
                    when k.kind = 'other_month' then case when order_month < bill_month then bill_delivery end
                    else bill_delivery end) as cents
    from pair,
         (values ('right'), ('order'), ('order_all'), ('whole'), ('same_month'), ('placed_inside'), ('other_month')) k(kind),
         (values (false), (true)) l(without_last_day)
    where not (l.without_last_day and (case when k.kind in ('order', 'order_all') then placed_at else issued_at end)::date = date '2026-09-30')
    group by all
),
told as (
    select measure, concat_ws('/', other_side, with_delivery, compare, without_last_day, with_unbilled) as variant, mon, cents,
           other_side::int + with_delivery::int + (compare <> 'month')::int + without_last_day::int + with_unbilled::int as n_flags,
           [case when other_side and measure = 'later'
                 then 'These orders are on the line of the month of their bill. Desmond has them in the month they were placed.' end,
            case when other_side and measure = 'earlier'
                 then 'These orders are on the line of the month they were placed. Philip has them in the month of their bill.' end,
            case when compare <> 'month'
                 then 'There are orders in it that were placed and billed in the same month. Only those with their bill in a later month count, and a later day is not enough.' end,
            case when with_delivery
                 then 'The delivery charges are in it. They have a query of their own, 2c. Here it is goods only, and the goods are on the order.' end,
            case when without_last_day then 'The last day of September is missing. A day with a time comes after the midnight where that day begins.' end,
            case when with_unbilled then 'There are orders in it that have no bill at all, such as the cancelled ones.' end] as advice
    from later_or_earlier
    union all
    select 'ordered', concat_ws('/', with_cancelled, with_delivery, without_last_day, without_no_rep, by_bill), mon, cents, with_cancelled::int + with_delivery::int + without_last_day::int + without_no_rep::int + by_bill::int,
           [case when by_bill then 'The orders are in the month of their bill here. Desmond counts them in the month they were placed. Add up the orders by their own day first, and the bills by theirs. Then join the two results on the month.' end,
            case when with_cancelled then 'The cancelled orders are still in it.' end,
            case when with_delivery then 'The delivery charges are in it. Desmond asked for goods only.' end,
            case when without_last_day then 'The orders of the last day of September are missing.' end,
            case when without_no_rep then 'The orders without a rep are missing. You need no names here, so you can leave out the join to dim_employee.' end]
    from ordered
    union all
    select 'billed', concat_ws('/', shape, delivery, without_last_day, by_order), mon, cents, (shape <> 'plain')::int + (delivery <> 0)::int + without_last_day::int + by_order::int,
           [case when by_order then 'The bills are in the month of their order here. Philip counts them in the month they were issued. Add up the bills by their own day first, and the orders by theirs. Then join the two results on the month.' end,
            case when delivery = -1 then 'The delivery charges are not in it. Philip asked for the whole bill.' end,
            case when delivery = 1 then 'The delivery charge is in it, and then added once more: amount_cents is the whole bill.' end,
            case when without_last_day then 'The bills of the last day of September are missing.' end,
            case when shape <> 'plain' then 'Some bills are in it more than once. You need only dim_invoice here, without the payments and the credit notes.' end]
    from billed
    union all
    select 'delivery', concat_ws('/', kind, without_last_day), mon, cents, (kind <> 'right')::int + without_last_day::int,
           [case when kind in ('order', 'order_all') then 'The charges are in the month of the order here. You are explaining Philip''s number, so take the month of the bill.' end,
            case when kind = 'whole' then 'These are the whole bills that have a delivery charge. Take only the charge itself.' end,
            case when kind in ('same_month', 'placed_inside', 'other_month') then 'The charges of some bills are missing. Every bill of the month counts here, whenever its order was placed.' end,
            case when without_last_day then 'The bills of the last day of September are missing.' end]
    from delivery
)
select measure, mon, coalesce(cents, 0) / 100.0 as dollars, n_flags, advice,
       dense_rank() over (order by measure, n_flags, variant) as slip_id
from told;

create temp table expected as
select distinct s.mon, s.measure, s.dollars
from slip s join measure m on m.measure = s.measure
where n_flags = 0 and mon in (7, 8, 9) and m.is_asked;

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
    count(distinct month_of(c.low))                              as n_months
from cell c
group by c.pos;

create temp table month_col as
select pos from col
where n_filled > 0 and n_month = n_filled and not is_year
  and (regexp_matches(low, 'mon|date|period|issue|placed') or n_months > 1)
order by regexp_matches(low, 'mon|date|period|issue|placed') desc, pos
limit 1;

-- The months as columns, and a line for each amount.
create temp table is_across as
select count(distinct month_of(low)) >= 2 and not exists (from month_col) as yes
from col where is_number and month_of(low) in (7, 8, 9);

-- One line for each month and each number, with the name of the number in a column.
create temp table is_tall as
select exists (
    select 1 from cell c join col k on k.pos = c.pos
    where not k.is_number and c.pos not in (select pos from month_col) and getvariable('step') in ('1', '4')
    group by c.pos
    having bool_or(regexp_matches(c.low, 'philip|bill|invoic')) and bool_or(regexp_matches(c.low, 'desmond|order'))
       and count(distinct c.low) between 2 and 6 and count(*) > count(distinct c.low)) as yes;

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
           when regexp_matches(low, 'left|check|differ|diff|gap|^rest|zero|control')      then 'none'
           when regexp_matches(low, 'later|next|leav|leaves|minus|not_yet')               then 'later'
           when regexp_matches(low, 'earl|before|prev|prior|arriv')                       then 'earlier'
           when regexp_matches(low, 'deliv|charge|ship|freight') and not regexp_matches(low, 'bill|invoic|with|incl|philip|goods') then 'delivery'
           when regexp_matches(low, 'philip|bill|invoic|issued|finance')                  then 'billed'
           when regexp_matches(low, 'desmond|order|placed|book|sold|goods|rep_|sales_team') then 'ordered'
       end as says,
       low like '%(%' as is_nameless
from col
where is_number and not is_year
  and pos not in (select pos from month_col)
  and not regexp_matches(low, '(^|_)(id|key|year|quarter|n|count|nr)$')
  and not regexp_matches(low, 'pct|percent|growth|share|grew')
  and (getvariable('step') in ('2a', '2b', '2c')
       or not (regexp_matches(low, 'count|cnt|^n$|^n_|num|qty|bills$|invoices$') and avg_num < 5000));

create temp table reading as
select a.pos, m.mon, sum(coalesce(c.num, 0)) as amount
from amount_col a
join cell c on c.pos = a.pos
join month_row m on m.rn = c.rn
where m.mon is not null and m.yr = 2026
group by a.pos, m.mon;

create temp table asked as select * from measure where is_asked;

-- First: a column that is right for one of the amounts, in dollars or in cents.
create temp table chosen as
select measure, pos, divisor, true as is_exact
from (
    select e.measure, r.pos, d.divisor
    from reading r
    join expected e on e.mon = r.mon
    cross join (values (1), (100)) d(divisor)
    group by e.measure, r.pos, d.divisor
    having bool_and(abs((case when e.measure in ('ordered', 'billed') then r.amount else abs(r.amount) end) / d.divisor - e.dollars) <= 1)
)
qualify row_number() over (partition by measure order by divisor, pos) = 1
    and row_number() over (partition by pos order by divisor) = 1;

-- Dollars or cents, for all the others: the largest column tells.
create temp table unit as
select case when max(total) > 10 * (select max(t) from (select sum(dollars) as t from slip join asked using (measure)
                                                        where mon in (7, 8, 9) and n_flags <= 1 group by measure, slip_id)) then 100 else 1 end as divisor
from (select pos, sum(abs(amount)) as total from reading group by pos);

-- Then: by the name.
insert into chosen
select a.says, a.pos, u.divisor, false
from amount_col a, unit u
where a.says in (select measure from asked)
  and a.says not in (select measure from chosen) and a.pos not in (select pos from chosen)
qualify row_number() over (partition by a.says order by a.is_nameless, a.pos) = 1;

-- Last: columns without a telling name, in the order of the form.
insert into chosen
with free_col as (
    select pos, row_number() over (order by pos) as k from amount_col
    where (is_nameless or says is null or getvariable('step') in ('2a', '2b', '2c')) and coalesce(says, '') <> 'none'
      and pos not in (select pos from chosen)
), free_measure as (
    select measure, row_number() over (order by ord) as k from asked
    where measure not in (select measure from chosen)
)
select m.measure, c.pos, u.divisor, false
from free_measure m join free_col c on c.k = m.k, unit u;

create temp table answer as
select c.measure, r.mon,
       case when c.measure in ('ordered', 'billed') then r.amount else abs(r.amount) end / c.divisor as dollars
from chosen c join reading r on r.pos = c.pos;

------------------------------------------------------------------ compare
create temp table diff as
select a.measure, a.mon, a.dollars - e.dollars as off,
       abs(a.dollars - e.dollars) <= 1 as same,
       abs(a.dollars - e.dollars) <= 1 + 0.5 * (select count(*) from pair where goods % 100 <> 0 and month(order_month) = a.mon) as near,
       a.dollars > 1.4 * e.dollars as is_far_too_high
from answer a join expected e on e.measure = a.measure and e.mon = a.mon;

create temp macro months_in_words(l) as
    case len(l) when 1 then l[1] when 2 then l[1] || ' and ' || l[2] when 3 then 'all three months' end;

create temp table result as
select m.ord, m.measure, m.label, m.hint,
       count(d.mon) > 0                                    as is_there,
       coalesce(bool_and(d.same), false)                   as is_right,
       coalesce(bool_and(d.near), false)                   as is_near,
       coalesce(bool_and(d.is_far_too_high), false)        as is_far_too_high,
       months_in_words(list(n.long order by n.mon) filter (where not d.same and d.off > 0)) as high_in,
       months_in_words(list(n.long order by n.mon) filter (where not d.same and d.off < 0)) as low_in
from asked m
left join diff d on d.measure = m.measure
left join month_name n on n.mon = d.mon
group by all;

create temp table fact as
select
    s.n_rows, s.n_layouts, getvariable('step')                              as step,
    (select count(*) from month_col)                                        as n_month_cols,
    (select count(*) from amount_col)                                       as n_amount_cols,
    (select count(*) from month_row where mon is null)                      as n_total_rows,
    (select count(*) from month_row where mon is not null and (mon not in (7, 8, 9) or yr <> 2026)) as n_other_months,
    (select count(distinct mon) from month_row where mon in (7, 8, 9) and yr = 2026)                as n_months,
    exists (select 1 from month_row where mon in (7, 8, 9) and yr = 2026 group by mon having count(*) > 1) as has_repeated,
    (select bool_and(is_right) from result)                                 as all_right,
    (select bool_or(divisor = 100) from chosen)                             as in_cents,
    exists (select 1 from chosen c1 join amount_col a1 on a1.pos = c1.pos
            join chosen c2 on c2.measure = a1.says join amount_col a2 on a2.pos = c2.pos
            where c1.is_exact and c2.is_exact and a1.says <> c1.measure and a2.says <> c2.measure
              and not a1.is_nameless and not a2.is_nameless)                as is_swapped,
    (select count(distinct divisor) > 1 from chosen where is_exact)         as is_mixed,
    (select a.name from chosen c join amount_col a on a.pos = c.pos where c.measure = 'ordered') as ordered_name,
    (select a.name from chosen c join amount_col a on a.pos = c.pos where c.measure = 'billed')  as billed_name
from shape s;

-- The names in step 4: do the two sales figures have a name each?
create temp macro bare(t) as regexp_replace(lower(t), '[^a-z]', '', 'g');
create temp table verdict as
select f.*,
       not (select yes from is_tall) and n_rows > 0 and n_layouts = 1 and n_month_cols > 0 and (n_months > 0 or n_other_months > 0) and n_amount_cols > 0 as readable,
       step = '4' and ordered_name is not null and billed_name is not null
           and (ordered_name like '%(%' or billed_name like '%(%')                       as is_unnamed,
       step = '4' and coalesce(bare(ordered_name) = bare(billed_name), false)            as is_same_name
from fact f;

-- The one slip, or the few together, that explain an amount in every month of the answer.
create temp table found_slip as
select a.measure, s.slip_id, any_value(s.advice) as advice
from answer a
join result r on r.measure = a.measure and not r.is_right
join slip s on s.measure = a.measure and s.mon = a.mon and s.n_flags > 0
group by a.measure, s.slip_id
having bool_and(abs(a.dollars - s.dollars) <= 1)
   and count(*) = (select count(*) from answer x where x.measure = a.measure)
qualify row_number() over (partition by a.measure order by any_value(s.n_flags), s.slip_id) = 1;

create temp table line (ord double, txt varchar);

-- Could the result be read at all?
insert into line
select 1, 'The query runs, but it gives no rows. If you have written a query, look at your WHERE: something in it lets nothing through. If the file is still empty, write your query in it and save the file.'
from verdict where n_rows = 0
union all
select 1, 'There is more than one query in the file, or its rows have different columns. Keep only the one query, and check again.'
from verdict where n_rows > 0 and n_layouts > 1
union all
select 2, case when (select yes from is_across)
               then 'I see the months next to each other, as columns. Turn it round: one line for each month, with the month in a column, and a column for each amount.'
               when n_rows = 1 then 'I see one line, and no month on it. There must be one line for each month, with the month in a column.'
               else 'I see no column with the months July, August and September 2026. There must be one line for each month, with the month in a column: 7, July or 2026-07, for example.' end
from verdict where n_rows > 0 and n_layouts = 1 and n_month_cols = 0
union all
select 3, 'I see no column with amounts that I can read. Plain numbers are best.'
from verdict where n_rows > 0 and n_layouts = 1 and n_month_cols > 0 and n_amount_cols = 0
union all
select 4, 'I see a line of its own for each number. There must be one line for each month, with a column for each number. Join the parts on the month in place of putting them under each other.'
from verdict where (select yes from is_tall) and n_layouts = 1 and n_month_cols > 0;

-- How the result is built.
insert into line
select 10, '[ok]      There is one line for each month: July, August and September.'
from verdict where readable and n_months = 3 and n_other_months = 0 and not has_repeated
union all
select 11, '[not yet] I see no line for '
        || (select string_agg(long, ' or ' order by mon) from month_name where mon not in (select mon from month_row where mon is not null and yr = 2026))
        || case when n_other_months > 0 and step in ('2a', '2b') then ', and there is a line for a month outside July to September 2026.' else '.' end
from verdict where readable and n_months < 3
union all
select 11.1, case
    when step = '2a' and not exists (from month_row where mon = 9)
        then '          An order of the end of September has its bill in October. Which of the two days does your WHERE ask for? And which month is on the line? (hint 2)'
    when step = '2b' and not exists (from month_row where mon = 7)
        then '          The orders for the line of July were placed in June. Which of the two days does your WHERE ask for? And which month is on the line? (hint 3)'
    when step = '2b' and not exists (from month_row where mon = 9)
        then '          An order that was placed in August and billed in September belongs on the line of September. Which month is on the line now? (hint 3)'
    end
from verdict where readable and n_months < 3
union all
select 12, '[not yet] There are months in it outside July to September 2026.'
    || case step when '1' then ' (hint 1)' when '2a' then ' Look at the dates in your WHERE, and at the month you group by. (hint 2)'
                 when '2b' then ' Look at the dates in your WHERE, and at the month you group by. (hint 3)' when '2c' then ' (hint 4)' else '' end
from verdict where readable and n_other_months > 0 and not (n_months < 3 and step in ('2a', '2b'))
union all
select 13, '[not yet] A month has more than one line. One is enough: look at what is in your GROUP BY'
    || case when step = '1' then ', and take out the reps and their names' else '' end || '. For now I add the lines of a month together.'
from verdict where readable and has_repeated
union all
select 14, '[note]    I left out ' || n_total_rows || case when n_total_rows = 1 then ' line without a month. I took it for a total.' else ' lines without a month. I took them for totals.' end
from verdict where readable and n_total_rows > 0
union all
select 15, '[note]    Your amounts are in cents. That is fine for this check, but people read dollars: divide by 100.'
from verdict where readable and in_cents and not is_mixed and not exists (from result where is_far_too_high)
union all
select 15, '[not yet] Some amounts are in dollars and some in cents. Divide each of them by 100.'
from verdict where readable and is_mixed
union all
select 16, '[not yet] Some columns have each other''s name. Look at what each one adds up.'
from verdict where readable and is_swapped;

-- Which column was taken for which amount, where the name does not say it.
insert into line
select 17, '[note]    I took ' || string_agg('"' || case when length(a.name) > 30 then a.name[1:27] || '...' else a.name end || '" for ' || m.label, ', ' order by m.ord) || '.'
from chosen c
join amount_col a on a.pos = c.pos
join measure m on m.measure = c.measure, verdict v
where v.readable and not c.is_exact and a.says is distinct from c.measure
  and (v.step in ('1', '4') or (select count(*) from amount_col) > 1)
having count(*) > 0;

-- The amounts.
insert into line
select 20 + r.ord,
    case
        when not is_there and n_months = 0 then null
        when not is_there then '[not yet] ' || label || ': I see no column for it.'
        when is_right     then '[ok]      ' || label || ': right' || case when v.n_months = 3 then ' in all three months.' else ' in the months that are there.' end
        else '[not yet] ' || label || ': ' ||
             concat_ws(', and ', 'too high in ' || high_in, 'too low in ' || low_in) || '.'
    end
from result r, verdict v
where v.readable;

-- What may be behind a wrong amount.
insert into line
select 20.1 + min(ord) + min(k) / 100.0, '          ' || txt          -- the same advice is given once, at the first amount it is for
from (
    select r.ord, r.hint, unnest(f.advice) as raw, generate_subscripts(f.advice, 1) as k, r.measure
    from found_slip f join result r on r.measure = f.measure, verdict v where v.readable
), lateral (select raw || ' (hint ' || hint || ')' as txt)
where raw is not null
group by txt;

insert into line
select 20.2 + r.ord, '          ' || case
    when v.step in ('2a', '2b', '2c') and (select max(dollars) from answer) between 1 and 400
        then 'These look like numbers of orders or bills. The form asks for dollars. (hint ' || hint || ')'
    when is_near and measure <> 'delivery'
        then 'It is only a few dollars off. This happens when each amount is rounded before they are added up. Add up first, and round last.'
    when is_far_too_high and measure in ('ordered', 'billed')
        then 'It is much too high. Rows are in it more than once. Add up the orders and the bills each in a query of their own. Then join the two results on the month. (hint ' || case when v.step = '4' then 6 else 1 end || ')'
    when v.step = '4' and measure in ('later', 'earlier', 'delivery')
        then 'Is your query for this column right when it runs alone, in the file of step ' || (select m.step from measure m where m.measure = r.measure) || '? Then copy it again. (hint 6)'
    when v.step = '4' then 'Is it right in 1-side-by-side.sql? Then copy it again from there. (hint 6)'
    when measure = 'ordered' then 'Compare it with your report of 01: add up all the lines of one month. (hint 1)'
    when measure = 'billed' then 'Compare it with the sales in your report of 02. (hint 1)'
    else 'Take away the sum and look at the single rows: the order, its two days and the amount. Does every row belong there? (hint ' || hint || ')' end
from result r, verdict v
where v.readable and r.is_there and not r.is_right
  and r.measure not in (select measure from found_slip);

-- The names in step 4.
insert into line
select 30, '[not yet] One of the two numbers has no name yet. Give each a name with AS: the ones you chose in step 3.'
from verdict where readable and is_unnamed
union all
select 30, '[not yet] The two numbers have the same name, "' || ordered_name || '"' || case when ordered_name <> billed_name then ' and "' || billed_name || '"' else '' end
    || '. Then nobody can tell which is which, and Marian will ask the same question next month. Give each a name of its own. (hint 5)'
from verdict where readable and is_same_name and not is_unnamed
union all
select 31, '[note]    One of the two is still called just "sales". That can be right, when your definition says which one it is. Would Desmond, Philip and Marian all read it the same way?'
from verdict where readable and step = '4' and not is_same_name and not is_unnamed and (bare(ordered_name) = 'sales' or bare(billed_name) = 'sales')
union all
select 31, '[note]    There is a person in the name of your numbers. That says who uses the number, not what is counted. What would somebody new make of it?'
from verdict where readable and step = '4' and (regexp_matches(lower(ordered_name), 'desmond|philip') or regexp_matches(lower(billed_name), 'desmond|philip'));

insert into line
select 90, '' union all
select 91, case
    when readable and all_right and n_months = 3 and n_other_months = 0 and not has_repeated and not is_swapped and not is_mixed
         and not is_unnamed and not is_same_name
    then 'All right. ' || case step
        when '1'  then 'These are the two numbers from the meeting. Do you see in your two queries what is different? Then go on with 2a.'
        when '2a' then 'These orders are in Desmond''s month and not in Philip''s. Go on with 2b.'
        when '2b' then 'These orders are in Philip''s month and not in Desmond''s. Go on with 2c.'
        when '2c' then 'That was the last column of the bridge. Fill in the form and see that every line ends at Philip''s number. Then comes step 3, the decision.'
        else 'This is a report both of them can use. I do not judge 3-decision.md: there is more than one good answer. Compare yours with the one in solution.md, and with the reasons against it there.' end
    else 'Not there yet. Change your query, save it and check again.' end
from verdict;

select txt from line where txt is not null order by ord;
