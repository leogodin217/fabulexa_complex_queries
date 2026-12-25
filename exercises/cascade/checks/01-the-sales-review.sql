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
--   * one line per rep and month, or one line per rep with a column a month;
--   * dollars or cents, with or without rounding at the end, also as text ($1,234);
--   * the line without a rep may be empty or have any label, with or without a territory;
--   * total lines are left out;
--   * it never prints an expected amount or the name of a missing rep.
.mode list
.headers off

------------------------------------------------------------------ expected
create temp table base as
select
    e.name                                      as rep,
    te.name                                     as territory,
    month(o.placed_at)                          as mon,
    o.amount_cents,
    o.delivery_charge_cents,
    o.status = 'cancelled_before_pick'             as is_cancelled,
    o.placed_at >= timestamp '2026-09-30'          as is_last_day,
    o.sales_rep_id is null                      as no_rep_on_order,
    a.sales_rep_id is null                      as no_rep_on_account
from dim_order o
join dim_account a on a.account_id = o.account_id
left join dim_employee e on e.employee_id = o.sales_rep_id
left join dim_territory te on te.territory_id = e.territory_id
where o.placed_at >= timestamp '2026-07-01'
  and o.placed_at <  timestamp '2026-10-01';

create temp table expected as
select
    coalesce(rep, '(no rep)')                       as rep,
    any_value(territory)                            as territory,
    mon,
    sum(amount_cents) / 100.0                       as dollars,
    count(*) filter (where amount_cents % 100 <> 0) as with_cents
from base
where not is_cancelled
group by 1, 3;

create temp table month_name as
select * from (values (7, 'jul', 'July'), (8, 'aug', 'August'), (9, 'sep', 'September')) t(mon, short, long);

-- What the total becomes when one or more of the ticket's rules is missed.
create temp table slip as
select
    with_cancelled, with_delivery, without_last_day, without_no_rep,
    (select sum(amount_cents + case when with_delivery then delivery_charge_cents else 0 end) / 100.0
     from base
     where (with_cancelled or not is_cancelled)
       and not (without_last_day and is_last_day)
       and not (without_no_rep = 1 and no_rep_on_order)
       and not (without_no_rep = 2 and no_rep_on_account)) as dollars
from (values (false), (true)) a(with_cancelled),
     (values (false), (true)) b(with_delivery),
     (values (false), (true)) c(without_last_day),
     (values (0), (1), (2))   d(without_no_rep);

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

create temp table col as
select
    c.pos,
    any_value(c.col)                                                       as name,
    lower(any_value(c.col))                                                as low,
    count(c.txt)                                                           as n_filled,
    count(c.txt) = count(c.num) and count(c.txt) > 0                       as is_number,
    count(distinct c.low) filter (where c.low in (select lower(name) from dim_employee))        as n_people,
    count(distinct c.low) filter (where c.low in (select lower(employee_id) from dim_employee)) as n_people_ids,
    count(distinct c.low) filter (where c.low in (select lower(name) from dim_territory))       as n_territories
from cell c
group by c.pos;

create temp table place as
select
    (select pos from col where n_people > 0
     order by low like '%manager%' or low like '%lead%', n_people desc, pos limit 1) as rep_pos,
    (select pos from col where n_territories > 0
     order by n_territories desc, pos limit 1)                                       as ter_pos;

-- A month written as 7, 07, 2026-07, 2026-07-01, 202607, Jul, July 2026 ...
create temp macro month_of(t) as
    case
        when (t like '%jul%')::int + (t like '%aug%')::int + (t like '%sep%')::int > 1 then null
        when t like '%jul%' then 7
        when t like '%aug%' then 8
        when t like '%sep%' then 9
        else try_cast(regexp_extract(regexp_replace(replace(t, '2026', ' '), '^26[-/]', ''), '\d+', 0)[1:2] as integer)
    end;

-- In the column headings: which month does this column hold?
create temp table wide_col as
select pos, month_of(low) as mon
from col, place
where is_number
  and pos is distinct from rep_pos and pos is distinct from ter_pos
  and not regexp_matches(low, '(^|_)(id|key)$')
  and month_of(low) in (7, 8, 9);

-- In the rows: is there a column that holds the month?
create temp table long_col as
select c.pos
from cell c
join col k on k.pos = c.pos, place
where c.pos is distinct from rep_pos and c.pos is distinct from ter_pos
  and c.txt is not null
  and not regexp_matches(k.low, '(^|_)id$')
group by c.pos, k.low
having bool_and(month_of(c.low) is not null and month_of(c.low) between 1 and 12)
   and bool_or(month_of(c.low) in (7, 8, 9))
   and (bool_and(month_of(c.low) in (7, 8, 9)) or regexp_matches(k.low, 'mon|date|period|placed'))
   and max(length(c.low)) > 0
order by regexp_matches(k.low, 'mon') desc, c.pos
limit 1;
delete from long_col where (select count(distinct mon) from wide_col) = 3;

create temp table amount_col as
select pos, low,
       regexp_matches(low, 'count|cnt|num|qty|quantity|orders$|^n$|rank|pct|percent|share') as looks_like_count,
       regexp_matches(low, 'total|quarter|q3|running')                                    as looks_like_total
from col, place
where is_number
  and pos is distinct from rep_pos and pos is distinct from ter_pos
  and pos not in (select pos from long_col)
  and not regexp_matches(low, '(^|_)(id|key)$');

-- Three nameless amounts in a row are taken as July, August, September.
insert into wide_col
select pos, 6 + row_number() over (order by pos)
from amount_col
where not looks_like_count and not looks_like_total
  and not exists (from wide_col) and not exists (from long_col)
  and (select count(*) from amount_col where not looks_like_count and not looks_like_total) = 3;

-- Every way of reading an amount: which row, which month, which column.
create temp table reading as
with labelled as (
    select
        r.rn,
        p.low                                                as rep_low,
        t.txt                                                as territory,
        m.low                                                as month_low,
        exists (from cell x where x.rn = r.rn and x.low like '%total%') as says_total
    from answer_row r
    cross join place
    left join cell p on p.rn = r.rn and p.pos = place.rep_pos
    left join cell t on t.rn = r.rn and t.pos = place.ter_pos
    left join cell m on m.rn = r.rn and m.pos = (select pos from long_col)
)
select
    l.rn,
    coalesce((select name from dim_employee where lower(name) = l.rep_low), '(no rep)') as rep,
    l.territory,
    l.says_total,
    case
        when exists (from long_col) then month_of(l.month_low)
        when exists (from wide_col) then w.mon
        else 0                                              -- 0: the whole quarter
    end                                                     as mon,
    a.pos,
    a.looks_like_count, a.looks_like_total,
    coalesce(c.num, 0)                                      as amount,
    case
        when exists (from long_col) then l.month_low is not null
        else true
    end                                                     as has_month
from labelled l
cross join amount_col a
join cell c on c.rn = l.rn and c.pos = a.pos
left join wide_col w on w.pos = a.pos
where exists (from long_col) or not exists (from wide_col) or w.mon is not null;

-- Lines that are totals: they say so, have no month in a report with months,
-- or have no rep and far more on them than the orders without a rep can have.
create temp table total_row as
with by_row as (
    select rn, pos, any_value(rep) as rep, bool_or(says_total) as says_total,
           bool_and(has_month) as has_month, sum(amount) as amount
    from reading group by rn, pos
),
named as (                                                  -- the column with the most money in it
    select pos, sum(amount) as amount from by_row where rep <> '(no rep)' group by pos
    order by amount desc limit 1
)
select distinct b.rn
from by_row b left join named n on n.pos = b.pos
where (b.rep = '(no rep)' and b.says_total)
   or not b.has_month
   or (b.rep = '(no rep)' and n.amount > 0 and b.amount > 0.03 * n.amount);
delete from reading where rn in (select rn from total_row);

create temp table wanted as
select rep, any_value(territory) as territory, mon, sum(dollars) as dollars, sum(with_cents) as with_cents
from (
    select rep, territory, mon, dollars, with_cents from expected
    where exists (from long_col) or exists (from wide_col)
    union all
    select rep, territory, 0, dollars, with_cents from expected
    where not exists (from long_col) and not exists (from wide_col)
)
group by rep, mon;

-- Dollars or cents? Whichever brings the total nearer to the expected one.
create temp table unit as
select r.pos, r.mon0 as mon,
       case when r.amount > 0 and abs(ln(r.amount / 100 / w.dollars)) < abs(ln(r.amount / w.dollars))
            then 100 else 1 end as divisor
from (select pos, case when exists (from wide_col) and not exists (from long_col) then mon else -1 end as mon0,
             sum(amount) as amount
      from reading group by 1, 2) r
join (select case when exists (from wide_col) and not exists (from long_col) then mon else -1 end as mon0,
             sum(dollars) as dollars
      from wanted group by 1) w on w.mon0 = r.mon0;

-- When more than one column could be the amount, take the one that fits best.
create temp table chosen as
with fit as (
    select r.pos, u.mon, u.divisor,
           count(*) filter (where abs(r.amount / u.divisor - w.dollars) <= 1) as n_fit,
           sum(r.amount) as amount,
           bool_or(r.looks_like_count) as looks_like_count,
           bool_or(r.looks_like_total) as looks_like_total
    from reading r
    join unit u on u.pos = r.pos and u.mon in (-1, r.mon)
    left join wanted w on w.rep = r.rep and w.mon = r.mon
    group by r.pos, u.mon, u.divisor
)
select pos, mon, divisor from fit
qualify row_number() over (partition by mon
    order by n_fit desc, looks_like_count, looks_like_total, amount desc, pos) = 1;

create temp table answer as
select r.rn, r.rep, r.territory, r.mon, r.amount / c.divisor as dollars
from reading r
join chosen c on c.pos = r.pos and c.mon in (-1, r.mon);

------------------------------------------------------------------ compare
create temp table diff as
select
    coalesce(a.rep, w.rep) as rep,
    coalesce(a.mon, w.mon) as mon,
    coalesce(a.dollars, 0) as dollars,
    coalesce(w.dollars, 0) as wanted,
    coalesce(a.n_lines, 0) as n_lines,
    abs(coalesce(a.dollars, 0) - coalesce(w.dollars, 0)) <= 1 as same,
    abs(coalesce(a.dollars, 0) - coalesce(w.dollars, 0)) <= 1 + 0.5 * coalesce(w.with_cents, 0) as near
from (select rep, mon, sum(dollars) as dollars, count(*) as n_lines from answer group by rep, mon) a
full join wanted w on w.rep = a.rep and w.mon = a.mon;

create temp table by_rep as
select rep, abs(sum(dollars) - sum(wanted)) <= 3 as same from diff group by rep;

create temp table fact as
select
    (select n_rows from shape)                                        as n_rows,
    (select n_layouts from shape)                                     as n_layouts,
    (select rep_pos from place)                                       as rep_pos,
    (select ter_pos from place)                                       as ter_pos,
    (select max(n_people_ids) from col)                               as n_people_ids,
    (select count(*) from amount_col)                                 as n_amount_cols,
    exists (from long_col)                                            as is_long,
    not exists (from long_col) and exists (from wide_col)             as is_wide,
    (select count(*) from total_row)                                  as n_total_rows,
    (select bool_or(divisor = 100) from chosen)                       as in_cents,
    (select sum(dollars) from answer)                                 as total,
    (select sum(dollars) from wanted)                                 as wanted_total,
    (select count(distinct rep) from answer where rep <> '(no rep)' and dollars <> 0)   as n_reps,
    (select count(distinct rep) from wanted where rep <> '(no rep)')  as wanted_reps,
    (select count(distinct w.rep) from wanted w where w.rep <> '(no rep)'
        and w.rep not in (select rep from answer))                    as n_missing_reps,
    exists (from answer where rep = '(no rep)' and dollars <> 0)      as has_no_rep_line,
    (select count(*) from diff where n_lines > 1)                     as n_repeated,
    (select count(*) from answer where mon not in (0, 7, 8, 9))       as n_other_months,
    (select bool_and(near) from diff)                                 as all_near,
    (select bool_and(same) from diff)                                 as all_same,
    (select count(distinct rep) from diff where not same and rep <> '(no rep)' and n_lines > 0) as n_other_amounts,
    (select count(distinct a.rep) from answer a join wanted w on w.rep = a.rep
        where a.rep <> '(no rep)' and a.dollars <> 0
          and lower(coalesce(a.territory, '')) <> lower(w.territory)) as n_other_territories;

create temp table verdict as
select
    f.*,
    abs(total - wanted_total) <= 15 or coalesce(all_near, false) as total_ok,
    case when n_rows > 0 and n_layouts = 1 and rep_pos is not null and n_amount_cols > 0 and total is not null
         then true else false end as readable
from fact f;

-- The one slip, or the few together, that explain a wrong total exactly.
create temp table found_slip as
select s.* from slip s, verdict v
where v.readable and not v.total_ok and abs(v.total - s.dollars) <= 15
order by abs(v.total - s.dollars) limit 1;

create temp table absent_month as
select * from month_name where mon not in (select mon from answer);

-- Money the report has besides the column that was compared (a year or a count is too small).
create temp table other_amount as
select c.pos
from cell c
join amount_col a on a.pos = c.pos
where not a.looks_like_count and c.pos not in (select pos from chosen)
group by c.pos
having avg(c.num) > 3000;

create temp table line (ord integer, txt varchar);

-- Could the result be read at all?
insert into line
select 1, 'Your query runs, but it gives no rows. If my_query.sql is still empty, write your query in it and save the file. If it is not, look at your WHERE: something in it lets nothing through.'
from verdict where n_rows = 0
union all
select 1, 'There is more than one query in the file, or its rows have different columns. Keep only the query that makes the report, and check again.'
from verdict where n_rows > 0 and n_layouts > 1
union all
select 2, case when n_people_ids > 0
               then 'I see the number of each rep, such as E-0101, but not the name. The ticket asks for the name: it is in dim_employee.'
               else 'I see no column with the names of the reps. I look for the whole name in one column, written as in dim_employee: Desmond Achterberg, for example.' end
from verdict where n_rows > 0 and n_layouts = 1 and rep_pos is null
union all
select 3, 'I see no column with amounts that I can read. Plain numbers are best.'
from verdict where n_rows > 0 and n_layouts = 1 and rep_pos is not null and (n_amount_cols = 0 or total is null);

-- How the report is built.
insert into line
select 10, '[ok]      The report has the names of the reps and amounts of money.' from verdict where readable
union all
select 11, case when ter_pos is null then '[not yet] I see no column with the names of the territories. The ticket asks for them next to the rep.'
                when n_other_territories > 0 then '[not yet] The territory is not the expected one for ' || n_other_territories || case when n_other_territories = 1 then ' rep.' else ' reps.' end
                else '[ok]      The territory is next to the name.' end
from verdict where readable
union all
select 12, case when is_long and exists (from absent_month)
                then '[not yet] I see no lines for ' || (select string_agg(long, ' or ' order by mon) from absent_month) || '. (hint 2)'
                when is_long then '[ok]      There is a line for each month.'
                when is_wide and (select count(distinct mon) from wide_col) = 3 then '[ok]      There is a column for each month.'
                when is_wide then '[not yet] I found a column for only '
                    || (select string_agg(long, ' and ' order by mon) from month_name where mon in (select mon from wide_col))
                    || '. If the other months are there, put the month in the name of the column.'
                else '[not yet] The months are not there yet. I compare the whole quarter for now, which is a good first step.' end
from verdict where readable
union all
select 13, '[not yet] There are months in the report outside July to September.' from verdict where readable and n_other_months > 0
union all
select 14, '[not yet] Some reps have more than one line' || case when is_long then ' for the same month' else '' end
        || '. One line is enough: look at what is in your GROUP BY.'
from verdict where readable and n_repeated > 0
union all
select 15, '[note]    I left out ' || n_total_rows || case when n_total_rows = 1 then ' line that looks' else ' lines that look' end || ' like a total.'
from verdict where readable and n_total_rows > 0;

-- The total.
insert into line
select 20, '[ok]      The total of the report is right: every order that counts is in it, once.'
from verdict where readable and total_ok
union all
select 20, '[not yet] The total of the report is ' || case when total > wanted_total then 'too high.' else 'too low.' end
from verdict where readable and not total_ok
union all
select 21, '          The cancelled orders are still in it. Which values does dim_order.status have? (hint 3)' from found_slip where with_cancelled
union all
select 22, '          The delivery charges are in it. The ticket asks for goods only. (hint 3)' from found_slip where with_delivery
union all
select 23, '          The orders of the last day of the quarter are missing. (hint 2)' from found_slip where without_last_day
union all
select 24, '          Some orders have no rep, and they are missing. The ticket asks to keep them. (hint 4)' from found_slip where without_no_rep > 0
union all
select 25, case
        when is_wide and (select count(distinct mon) from wide_col) < 3 then '          A month is missing, so that is expected. Add the month first.'
        when is_long and exists (from absent_month) then '          A month is missing, so that is expected. Add the month first.'
        when total < 0.02 * wanted_total then '          The amounts are very small. Are they in dollars?'
        when n_other_months > 0 then '          Look at the dates first: only July, August and September 2026 count. (hint 2)'
        when total > 1.3 * wanted_total then '          It is much too high. Are orders counted more than once, or from other months? A join to a table with several rows for one order repeats the order.'
        when total < 0.7 * wanted_total then '          It is much too low. Take your joins and filters away one at a time, and see which one loses the orders.'
        else '          Test it with the small query under "Check it yourself" in the ticket: first the dates, then the cancelled orders, then the joins.' end
from verdict where readable and not total_ok and not exists (from found_slip);

-- The lines. Only worth reading once the total is right.
insert into line
select 30, '[not yet] First get the total right, then check again. The lines of the reps come after that.'
from verdict where readable and not total_ok
union all
select 30, '[ok]      ' || n_reps || ' reps and the line without a rep: the right number, and every amount is right.'
from verdict where readable and total_ok and all_same and n_reps = wanted_reps
union all
select 30, '[not yet] The amounts are nearly right, a few dollars off. This happens when each order is rounded before the orders are added up. Add up first, and round last.'
from verdict where readable and all_near and not all_same
union all
select 30, '[not yet] ' || n_reps || case when n_reps = 1 then ' rep' else ' reps' end
        || case when n_reps = wanted_reps and n_missing_reps > 0 then '.' when n_reps = wanted_reps then ', the right number.' when n_reps > wanted_reps then ': more than expected.' else ': fewer than expected.' end
        || case when n_other_amounts > 0 then ' ' || n_other_amounts || ' of them ' || case when n_other_amounts = 1 then 'has' else 'have' end
             || ' other amounts than expected: '
             || (select string_agg(rep, ', ' order by rep) from (select distinct rep from diff where not same and rep <> '(no rep)' and n_lines > 0)) || '.'
           else '' end
from verdict where readable and total_ok and not all_near
union all
select 31, '[not yet] ' || n_missing_reps || case when n_missing_reps = 1 then ' rep who should be in the report is' else ' reps who should be in the report are' end || ' not there.'
from verdict where readable and total_ok and not all_near and n_missing_reps > 0
union all
select 32, '[not yet] The line without a rep has another amount than expected.'
from verdict where readable and total_ok and not all_near and has_no_rep_line
    and exists (from diff where rep = '(no rep)' and not same)
union all
select 33, '          So no order is lost, but some stand on the wrong line. Take one of these reps and look at where the orders on that line come from. (hint 6)'
from verdict where readable and total_ok and not all_near
    and exists (from by_rep where not same)
union all
select 33, '          Each rep has the right amount for the quarter, but not in the right months. Look at how the month is worked out. (hint 5)'
from verdict where readable and total_ok and not all_near
    and not exists (from by_rep where not same)
union all
select 40, '[note]    Your amounts are in cents. That is fine for this check, but the ticket asks for dollars: divide by 100 before you send it.'
from verdict where readable and in_cents;

-- More than one column could be the amount: say which one was compared.
insert into line
select 16, '[note]    I compared the amounts in ' || string_agg('"' || case when length(k.name) > 30 then k.name[1:27] || '...' else k.name end || '"', ', ' order by k.pos) || ' and did not look at your other amounts.'
from col k, verdict v
where v.readable and k.pos in (select pos from chosen)
  and exists (from other_amount)
having count(*) > 0;

insert into line
select 90, '' union all
select 91, case when readable and total_ok and all_same and ter_pos is not null and n_other_territories = 0
                 and (is_long or is_wide) and n_repeated = 0 and n_other_months = 0
    then 'All right. This is the report the ticket asks for. Now read solution.md: it shows one way to write it, and what to look out for.'
    when readable and total_ok and all_same and ter_pos is not null and n_other_territories = 0
         and not is_long and not is_wide and n_repeated = 0
    then 'Step 1 is right. Now split each line into the three months, and check again.'
    else 'Not there yet. Change your query, save it and check again.' end
from verdict;

select txt from line order by ord;
