# Acute hospital trust: performance warehouse

Covers 2023-01-01 00:00 to 2025-12-31 00:00 (UTC). 36 tables, listed under [Tables](#tables).

## Overview

An acute NHS hospital trust: emergency and elective patients flow from two
arrival streams (maternity patients arrive on one of their own) through A&E,
inpatient wards, outpatient clinics, diagnostics, cancer and surgical
pathways, then post-discharge follow-up and the Friends and Family Test,
competing for consultants and for three kinds of booking diary (outpatient
clinics, cancer clinics, operating lists) over three years (2023-01-01 to
the extract's end at 2025-12-31 00:00).

This warehouse is the clinical substrate for the **NHS performance pack**
teaching track. It carries every *ingredient* of a monthly trust performance
pack (the clinical milestone streams, the pathway state journeys, the
reference catalogues and tariffs) and none of the computed **metrics**: there
is no monthly A&E percentage, no readmission rate, no occupancy census, no
income summary. Those are the reference query's job, and the spec below is
what that query implements.

The exercises themselves (one canonical layered reference query, the monthly
performance pack, and the maintenance exercises against it) live in
[fabulexa_complex_queries](https://github.com/leogodin217/fabulexa_complex_queries),
which also has a ready-made nhs warehouse as a DuckDB file, so the track can
be run without forge. If you wrote queries for an nhs warehouse with other
names, the table in `dimensional.yaml`'s header may have them: it maps the 31
table names of an earlier one onto this one (kept or renamed, with reasons).

The metric catalog descends from the retired
[nhs_sql_practice_data](https://github.com/leogodin217/nhs_sql_practice_data)
practice track, recalibrated to this warehouse. Three of that track's
documented limitations are lifted here and become material:

- **The true 4-hour standard.** The old data had no ED departure event, so
  time-to-assessment stood in as a proxy. Here the A&E journey
  (`fact_pathway_state` rows with `pathway_type = 'ed_attendance'`)
  carries both ends: 8,539 of the 8,540
  attendances reach a departure state by the extract's end, so
  arrival-to-departure is directly computable.
- **True bed occupancy.** The old track could only count assignments per bed
  (throughput). Here every stay is an interval of its own, from the bed taken
  (`fact_ward_stay.assigned_at`) to the bed freed at discharge or death
  (`fact_ward_stay.left_at`), so a real midnight census is computable for all
  2,843 stays; 31 are still in a bed at the extract's end. A ward's beds are
  its capacity: it never holds more patients than `dim_ward.total_beds`, and
  a patient who finds every bed of their specialty taken waits for one
  (`fact_specialty_queue_wait`).
- **Interval-based consultant utilisation.** Each hold of a consultant is an
  interval (`fact_consultant_allocation`, allocated to released) and each
  consultant has a capacity denominator (`dim_consultant.case_capacity`);
  `fact_consultant_caseload` is the same holds already summed per
  consultant, and it agrees with a count of open holds at every one of its
  26,047 change points.

### NHS metric catalog — definitions and national targets

Monthly, and by specialty where attribution is defined (see the spec below).
Every derivation names only tables and columns in this export. One pass
through a pathway (one attendance, one spell, one referral) is one
`(patient_id, pathway_number)` pair in a milestone fact:
`pathway_number` counts that patient's passes through that one pathway. In
`fact_pathway_state` a pass is `(patient_id, pathway_type,
pathway_number)`, and a milestone fact joins it on `(patient_id,
pathway_number)` plus the `pathway_type` its milestones belong to.

**Access and performance targets**

1. **A&E 4-hour standard** —
   [target: 78% by March 2026, 95% constitutional](https://www.england.nhs.uk/statistics/statistical-work-areas/ae-waiting-times-and-activity/).
   Per ED attendance (`fact_pathway_state` with `pathway_type =
   'ed_attendance'`): the clock runs from the `arrived` row's
   `fact_pathway_state.entered_at` to the `entered_at` of the
   `discharged_home` or `admitted` row of the same attendance: arrival to
   *departure*, the real standard. The `ed_arrival` milestone's
   `fact_emergency_care.occurred_at` is the same arrival instant on all
   8,540 attendances. Over the whole extract 98.2% of attendances depart
   within four hours (median 113 minutes, longest 7.5 hours). The
   `ed_assessment` milestone is the old track's proxy, **not** the standard's
   endpoint.

   ```sql
   -- on the dimensional.yaml export
   WITH attendance AS (
       SELECT patient_id, pathway_number,
              min(entered_at) FILTER (WHERE state = 'arrived') AS arrived_at,
              min(entered_at) FILTER (
                  WHERE state IN ('discharged_home', 'admitted')) AS departed_at
       FROM fact_pathway_state
       WHERE pathway_type = 'ed_attendance'
       GROUP BY patient_id, pathway_number
   )
   SELECT count(*) AS attendances,
          count(departed_at) AS departed,
          round(100.0 * count(*) FILTER (
              WHERE departed_at - arrived_at <= INTERVAL 4 HOUR)
              / count(departed_at), 1) AS within_4h_pct
   FROM attendance;
   ```

   Result:

   | attendances | departed | within_4h_pct |
   |---:|---:|---:|
   | 8,540 | 8,539 | 98.2 |

2. **Cancer 28-day Faster Diagnosis Standard** —
   [target: 75%, rising to 80% by March 2026](https://www.england.nhs.uk/statistics/statistical-work-areas/cancer-waiting-times/).
   Per cancer referral (`fact_cancer_pathway`): the `cancer_referral`
   milestone's `occurred_at` to the `cancer_diagnosis_confirmed` milestone's
   (28 days). There are 2,346 referrals; 2,270 reach a confirmed diagnosis,
   and only 36.3% of those within 28 days. The 62-day standard runs from the
   same referral to the first treatment. That is not a milestone: it is the
   `entered_at` of the state `treatment_started` in `fact_pathway_state`
   (`pathway_type = 'cancer_pathway'`, joined on `patient_id` and
   `pathway_number`), and 2,213 of the 2,346 referrals reach it. The decision
   to treat (`cancer_treatment_decision`) starts the 31-day standard instead,
   which ends at the same treatment. The two-week wait, from the referral to
   `cancer_first_seen` (14 days), was
   [retired as a standard on 1 October 2023](https://www.england.nhs.uk/wp-content/uploads/2023/08/PRN00654ii-changes-to-cancer-waiting-times-standards-from-1-october-2023-letter.pdf),
   inside this data's years.
3. **Diagnostic 6-week wait (DM01)** —
   [target: ≥99% within 42 days](https://www.england.nhs.uk/statistics/statistical-work-areas/diagnostics-waiting-times-and-activity/monthly-diagnostics-waiting-times-and-activity/).
   Per diagnostic request (`fact_diagnostics`): `diagnostic_ordered` to
   `diagnostic_performed`. A request ordered but never performed (5 of 5,295
   at the extract's end) is still waiting: it stays in the denominator. The
   modality is `dim_diagnostic_test.test_type`, reached through
   `fact_diagnostic_test` on `event_id`.

**Quality and outcome measures**

4. **30-day emergency readmission rate** —
   [benchmark: 12–14%](https://digital.nhs.uk/data-and-information/publications/statistical/compendium-emergency-readmissions/current).
   A discharge is an `inpatient_discharged` row's `entered_at` in
   `fact_pathway_state` (`pathway_type = 'inpatient_spell'`); a readmission
   is the same patient's next `admission` milestone in `fact_admitted_care`
   within 30 days (279 of 2,736 discharges). The care system also records
   its own loop: `fact_post_discharge` checks resolve through the
   post_discharge_followup journey's `readmitting` state in
   `fact_pathway_state` (293 rows). The two disagree by design (see the
   ambiguities).
5. **In-hospital mortality** —
   [context for SHMI / HSMR](https://digital.nhs.uk/data-and-information/publications/statistical/shmi).
   A death is a `fact_patient_status` interval with status `deceased` (76),
   equivalently the spell journey's `deceased` state. Crude rate = deaths
   over admissions (2,843 `admission` milestones); `dim_patient.comorbidity_count`
   and `dim_patient.frailty_band` are the casemix-stratification material
   the SHMI discussion needs.
6. **Delayed Transfer of Care (DTOC) delay** —
   [discontinued Feb 2020](https://www.england.nhs.uk/statistics/statistical-work-areas/delayed-transfers-of-care/);
   successor: [Discharge Delays](https://www.england.nhs.uk/statistics/statistical-work-areas/discharge-delays/acute-discharge-situation-report/).
   Per spell: the gap from the `medically_fit` row's `entered_at` in
   `fact_pathway_state` (`pathway_type = 'inpatient_spell'`) to the next
   `inpatient_discharged` (or `deceased`) row's of the same spell (median
   2.3 days). `dtoc_assessment` milestones in
   `fact_admitted_care` mark the formal assessments along the wait.
7. **Friends and Family Test recommendation rate** —
   [national positive rate typically ~85–90%](https://www.england.nhs.uk/fft/friends-and-family-test-data/).
   Outcomes on `fact_fft_response.outcome` (`very_good` … `very_poor`,
   `no_response`); invitations on `fact_fft` (1,866). Recommend rate =
   (`very_good` + `good`) over the chosen denominator (see the ambiguities,
   and the trap on how answers are recorded).

**Capacity, income and inequality**

8. **Bed occupancy vs the 85% standard** — NHS guidance treats sustained
   occupancy above 85% as a risk marker (infection, cancellations, handover
   delays). True midnight census: a stay occupies its bed from
   `fact_ward_stay.assigned_at` to `fact_ward_stay.left_at` (NULL while the
   patient is still in it). Count stays open at each `dim_date.date`
   midnight per ward against `dim_ward.total_beds`. Over the extract the
   trust runs at 25.9% of its 75 beds; 57 ward-days are above 85%, 23 of
   them full, and none is ever over (see the bed checks below).

   ```sql
   -- on the dimensional.yaml export
   SELECT w.ward_id, d.date,
          count(s.ward_id) AS occupied, w.total_beds,
          round(100.0 * count(s.ward_id) / w.total_beds, 1) AS occupancy_pct
   FROM dim_ward w
   CROSS JOIN dim_date d
   LEFT JOIN fact_ward_stay s
          ON s.ward_id = w.ward_id
         AND s.assigned_at <= CAST(d.date AS TIMESTAMP)
         AND (s.left_at IS NULL OR s.left_at > CAST(d.date AS TIMESTAMP))
   GROUP BY w.ward_id, d.date, w.total_beds
   ORDER BY occupancy_pct DESC, d.date, w.ward_id
   LIMIT 20;
   ```

   Result:

   | ward_id | date | occupied | total_beds | occupancy_pct |
   |---|---|---:|---:|---:|
   | WARD_002 | 2024-08-12 | 8 | 8 | 100.0 |
   | WARD_002 | 2024-08-13 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-01-26 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-01-27 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-06-06 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-12-08 | 8 | 8 | 100.0 |
   | WARD_006 | 2025-12-08 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-12-09 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-12-10 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-12-11 | 8 | 8 | 100.0 |
   | WARD_006 | 2025-12-11 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-12-12 | 8 | 8 | 100.0 |
   | WARD_006 | 2025-12-12 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-12-13 | 8 | 8 | 100.0 |
   | WARD_006 | 2025-12-13 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-12-14 | 8 | 8 | 100.0 |
   | WARD_006 | 2025-12-14 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-12-15 | 8 | 8 | 100.0 |
   | WARD_006 | 2025-12-15 | 8 | 8 | 100.0 |
   | WARD_002 | 2025-12-16 | 8 | 8 | 100.0 |

9. **Theatre utilisation** — `fact_operation` rows per theatre per
   `fact_operation.used_date_key` against
   `dim_theatre.sessions_per_day`.
10. **Casemix income** — `dim_procedure.tariff_gbp` × performed procedures:
    `fact_surgical_pathway.procedure_id` joined to `dim_procedure`, keeping
    `milestone = 'surgery_performed'` only (see the traps).
11. **Bed-day cost** — stay-interval days (`assigned_at` to `left_at`, or
    the extract's end) × `dim_ward.cost_per_bed_day_gbp`.
12. **Inequalities stratification** — `dim_patient.imd_decile` (1 most
    deprived … 10 least), quintile = `ceil(imd_decile / 2.0)`.
    The decile is constant per patient, but read it through the as-of join
    like any other patient attribute: uniformity is what keeps the join
    honest.
13. **Consultant utilisation** — per consultant, time-weighted
    `caseload` over `fact_consultant_caseload` intervals
    (`entered_at` to `exited_at`, or the extract's end) against
    `dim_consultant.case_capacity`. Over the extract the 33 consultants run
    at 13.5% of capacity. A patient gets a consultant picked at random among
    the free ones of the specialty, so one consultant can be full while the
    others are free: consultants of six of the seven specialties reach
    their capacity at some point (533 caseload intervals at it, 425 of them
    in specialty 300, whose five consultants carry one or two patients
    each). A consultant at capacity is not a wait: a patient queues only
    when every consultant of the specialty is full, and that happens only
    in specialty 300 (see the waits below).

### Performance pack spec — the reference query's shape

One row per **month × specialty × metric**. The pack is a single `WITH`
chain, strictly layered: base extracts → conforming CTEs → one CTE family
per metric — each independently SELECT-able — → assembly on the list of
months → final presentation. The final SELECT's key (month, specialty,
metric) is unique, so set-diff verification against a known-good pack works row-for-row.

**Conventions.**

- **Month.** An instant belongs to the month of its `*_date_key` row on
  `dim_date` (`dim_date.year`, `dim_date.month`). The calendar is exactly
  the extract's span, 2023-01-01 to 2025-12-31 (1,096 dates). The extract
  ends at midnight starting 31 December 2025, so that last date carries no
  activity and December 2025 is one day short. A journey row's month is
  its `fact_pathway_state.entered_date_key`.
- **Specialty.** A patient-level event is attributed to the main specialty
  of the consultant holding the patient at the event's instant
  (`fact_consultant_allocation` interval join on `patient_id`,
  `allocated_at <= instant AND (released_at IS NULL OR instant <
  released_at)`, then `dim_consultant.main_specialty_code`), `unattributed` when
  no hold covers it. Families with a native specialty surface
  (`dim_procedure`, `dim_diagnostic_test`, `dim_ward`,
  `dim_outpatient_clinic`, `dim_cancer_clinic`, `dim_operating_list`,
  `dim_specialty_queue` all carry `main_specialty_code`) may use their own; the reference query documents
  which rule each family uses. Specialties are NHS treatment-function codes
  held as text (`'110'`, `'180'`, `'300'`, `'301'`, `'320'`, `'340'`,
  `'501'`). Obstetrics (`'501'`) has consultants and a
  consultant queue but no ward, clinic or operating list of its own: its
  patients' beds, clinics and operating lists are general medicine's (`'300'`).
- **Patient attributes as of an event** are the `dim_patient` version whose
  `[valid_from, valid_to)` window contains the event instant — never the
  current (`valid_to IS NULL`) version.
- **Targets** are literals, each defined once in a header contract comment
  with its national definition and source (a later change request converts
  them to a `VALUES` CTE).
- **Denominators** follow the metric definitions above; every exclusion is
  a stated rule, not a join accident.

### Deliberate ambiguities

The spec picks one reading. The alternatives are real, and a reviewer of a
variant query should be able to say which one it implements.

- **Readmission source of truth** — the computed 30-day window over
  discharges and admissions, or the care system's own recorded loop
  (`readmitting` on the post_discharge_followup rows of
  `fact_pathway_state`). In this extract they give 279 vs 293; 277 readmissions are in both. The recorded loop has
  no 30-day cutoff: 16 of its 293 come more than 30 days after the
  discharge.
- **FFT denominator** — all recorded outcomes, outcomes excluding
  `no_response`, or all invitations (`fact_fft`). Three defensible rates.
- **Specialty attribution** — allocation-based vs the family's native
  dimension; they disagree whenever a patient's consultant works a
  different specialty than the ward, test, clinic or procedure involved. A
  consultant is held only by an A&E attendance, an inpatient spell or an
  operation (`fact_consultant_allocation.allocation_reason` says which), so under
  the allocation rule every outpatient and cancer milestone is
  `unattributed`, and a diagnostic milestone is attributed only when the
  patient happens to be in A&E or a spell (3,616 of 15,872).
- **The 4-hour clock's end for admitted patients** — the `admitted` state
  entry (chosen) vs the spell's first `ward_assignment` milestone in
  `fact_admitted_care` (a median 49 minutes later: admission triage and any wait for a bed);
  decision-to-admit vs
  arrival-on-ward is a real NHS definitional argument.
- **Census instant** — midnight head-count vs bed-days-over-days ratio: over
  the extract, 25.9% of the beds against 25.4%. They differ here because of
  the hour patients leave. About three quarters of the stays that end do so
  between 08:00 and 09:00, and the beds fill again through the day and the
  night, so midnight finds more of them taken than the average hour does. A
  stay that starts and ends on one day would also set them apart, since no
  midnight counts it; there is none in this extract.
- **Winter** — grouping by calendar year splits each winter across two
  rows; a winter season (Nov–Mar) belongs to the year it starts
  (`CASE WHEN month >= 11 THEN year ELSE year - 1 END`).

### Beds: three queries that return nothing

A bed is a unit of its ward's capacity: `dim_ward.total_beds` is both the
estate's bed count and the most patients the ward can hold at once. A spell
takes a bed when one is free on a ward of its specialty (or waits for one,
see `fact_specialty_queue_wait`) and keeps it to discharge or death:
`fact_ward_stay` is one row per bed held, `fact_ward_stay.assigned_at` to
`fact_ward_stay.left_at` (NULL while the patient is still in the bed at the
extract's end). Each query below states an invariant as the rows that would
break it, so on this export each returns nothing.

No ward is ever over its beds. Occupancy changes only when a stay starts or
ends; at an instant where one patient leaves and another arrives, the leaver
is counted out first.

```sql
-- on the dimensional.yaml export
-- expect: no rows
WITH edges AS (
    SELECT ward_id, assigned_at AS instant, 1 AS delta FROM fact_ward_stay
    UNION ALL
    SELECT ward_id, left_at, -1 FROM fact_ward_stay WHERE left_at IS NOT NULL
),
occupancy AS (
    SELECT ward_id, instant,
           SUM(delta) OVER (PARTITION BY ward_id ORDER BY instant, delta
                            ROWS UNBOUNDED PRECEDING) AS occupied
    FROM edges
)
SELECT o.ward_id, o.instant, o.occupied, w.total_beds
FROM occupancy o JOIN dim_ward w USING (ward_id)
WHERE o.occupied > w.total_beds;
```

A stay names no clinical event, but every stay starts at its spell's
`ward_assignment` milestone: the same patient, the same instant. No stay
lacks one:

```sql
-- on the dimensional.yaml export
-- expect: no rows
SELECT s.ward_id, s.sequence_number, s.patient_id, s.assigned_at
FROM fact_ward_stay s
WHERE NOT EXISTS (
    SELECT 1 FROM fact_admitted_care m
    WHERE m.milestone = 'ward_assignment'
      AND m.patient_id = s.patient_id
      AND m.occurred_at = s.assigned_at
);
```

and no `ward_assignment` milestone lacks its stay:

```sql
-- on the dimensional.yaml export
-- expect: no rows
SELECT m.event_id, m.patient_id, m.occurred_at
FROM fact_admitted_care m
WHERE m.milestone = 'ward_assignment'
  AND NOT EXISTS (
    SELECT 1 FROM fact_ward_stay s
    WHERE s.patient_id = m.patient_id AND s.assigned_at = m.occurred_at
);
```

Together they are the join that links a stay to its spell's care: on
`patient_id` and `fact_ward_stay.assigned_at = fact_admitted_care.occurred_at`
(2,843 stays, 2,843 `ward_assignment` milestones, one each).

### Waiting for a bed or a consultant

The consultants of a specialty share one queue, and so do its wards
(`dim_specialty_queue`: 12 queues, `dim_specialty_queue.waiting_for` saying which
resource). A patient who finds every consultant or every bed of their
specialty taken waits in that queue, sickest first, and
`fact_specialty_queue_wait` is one row per wait, `enqueued_at` to `left_at`
(when the patient gets one of them). Each wait ends at the instant its hold
starts: the 9 bed waits at their `fact_ward_stay.assigned_at`, the 33
consultant waits at their
`fact_consultant_allocation.allocated_at`, with the same `allocation_reason`.
A wait can also end without a hold, three ways: the patient gives up (their
patience runs out), is turned away, or leaves the queue on their own (a
transition of their own, or a discharge or death that ends the record). Such a
wait's `left_at` is not the start of any stay or allocation, and the patient's
next state, entered at that instant, tells which. Here none did: every one of
the 42 waits ends at its hold.

There are only 42 waits in three years, and only half of them are winter
pressure: 21 start between November and March. The biggest run of
consultant waits is April 2024 (14), and the bed waits all fall in
December 2025.

```sql
-- on the dimensional.yaml export
SELECT q.waiting_for, q.main_specialty_code, w.allocation_reason,
       count(*) AS waits,
       round(median(epoch(w.left_at - w.enqueued_at)) / 3600, 1) AS median_hours,
       round(max(epoch(w.left_at - w.enqueued_at)) / 3600, 1) AS longest_hours,
       count(*) FILTER (WHERE d.month >= 11 OR d.month <= 3) AS winter_waits
FROM fact_specialty_queue_wait w
JOIN dim_specialty_queue q USING (specialty_queue_id)
JOIN dim_date d ON d.date_key = w.enqueued_date_key
GROUP BY ALL
ORDER BY waits DESC;
```

Result:

| waiting_for | main_specialty_code | allocation_reason | waits | median_hours | longest_hours | winter_waits |
|---|---|---|---:|---:|---:|---:|
| consultant | 300 | inpatient_admission | 23 | 24.2 | 94.4 | 9 |
| consultant | 300 | operation | 10 | 62.0 | 92.0 | 3 |
| ward | 340 | ward_bed | 9 | 30.8 | 83.9 | 9 |

Specialty 300's consultants make 33 of the waits: 23 admitted patients
waiting to be triaged in (a median 24.2 hours, the longest 94.4) and 10 on
the day of surgery (median 62.0, longest 92.0). The 9 bed waits are all on
specialty 340's wards (median 30.8 hours). `fact_specialty_queue_wait.acquired_delay_ns`
is how much longer the patient waited once the consultant or the bed was
theirs, in nanoseconds (BIGINT; divide by 60e9 for minutes): 46.1 minutes on
average on the admission waits, 0 on the others. It is not in minutes because no
admission wait's delay is a whole number of them.

### Known traps

- **One journey table over nine pathways.** `fact_pathway_state` holds
  every pathway's state intervals (187,135 rows); `pathway_type` says which
  one a row belongs to. A query that reads one journey filters it:
  `WHERE pathway_type = 'ed_attendance'`. A patient who never entered a
  pathway has no rows for it, so counting rows or averaging durations per
  `pathway_type` counts only patients who entered. One row is one state
  interval of one pass, so the key is unique:

  ```sql
  -- on the dimensional.yaml export
  -- expect: no rows
  SELECT patient_id, pathway_type, pathway_number, entered_at, count(*)
  FROM fact_pathway_state
  GROUP BY ALL
  HAVING count(*) > 1;
  ```
- **A restart is a new row.** A row ends when the state changes or when the
  pathway starts again: the next pass's first row opens with
  `fact_pathway_state.pathway_number` one higher. Group a journey by
  `(patient_id, pathway_type, pathway_number)`, never by `state` alone.
- **A terminal state's interval is not a clinical duration.** A
  `discharged_home` or `admitted` row of the ed_attendance journey stays
  open (`fact_pathway_state.exited_at` NULL) until the patient's next
  arrival, which for 4,566 of 5,989 home discharges never comes. Time spent
  "in" a departure state is the gap between visits, not care.
- **Two `pathway` columns, one vocabulary.**
  `fact_pathway_state.pathway_type` and
  `fact_waiting_list_deterioration.pathway` both hold the bare pathway
  name (`ed_attendance`, `cancer_pathway`, ...), so a deterioration joins
  its journey on `(patient_id, pathway_number)` and `pathway_type =
  pathway`.
- **`pathway_number` is per pathway, not per patient.** It counts one
  patient's passes through one pathway, so the second A&E attendance and
  the second inpatient spell both carry 2 and are unrelated. Joining
  `fact_emergency_care` to `fact_admitted_care` on `(patient_id,
  pathway_number)` links 2,550 pairs, 81 of them an admission *before* its
  supposed A&E arrival. A join to `fact_pathway_state` on `(patient_id,
  pathway_number)` needs its `pathway_type` too.
- **No pass references another pass.** An A&E attendance that
  converts and the spell it becomes share only the patient and the clock;
  so do a discharge and its follow-up. Linking them is a temporal join (the
  `admission` milestone lands within a second of the A&E `admitted` state
  entry on all 2,550 conversions), the same technique real NHS data
  linkage uses. The other 293 spells start from a readmission, not from
  A&E. This is by construction in the data, deliberately preserved: no
  foreign key was withheld, and none exists to withhold.
- **`dim_patient` is SCD-2: versions are not patients.** 51,209 version
  rows over 15,359 patients (up to 24 versions of one person). Each new
  version changes at least one of `dim_patient.status`,
  `dim_patient.admission_count`, `dim_patient.hai_status`,
  `dim_patient.surgical_referred` or `dim_patient.cancer_referred`; 31,255 of
  the 35,850 version transitions change `status`. `COUNT(*)` does not count
  patients; counting versions does not count status changes; `LAG` over
  `status` does.
- **The window is timestamp-grain; the day is not the version.** 12,281
  patient-days carry more than one `dim_patient` version (up to 3: a
  patient can be `in_ed` and `admitted` within one afternoon), so
  `(patient_id, valid_from_date_key)` is **not** unique. As-of joins
  compare instants (the event timestamp against `[valid_from, valid_to)`),
  and joining or deduplicating at day grain through `*_date_key` columns
  collapses real same-day versions and fans out events. There are no
  zero-length versions: the instants carry the order.
- **The current version is the end of the data, not "now".** Joining facts
  to `valid_to IS NULL` rows reads every patient's final status (mostly
  `discharged` / `op_attended` / `cancer_treatment_started`, 76 `deceased`)
  into all of history. A patient attribute at event time is the
  `[valid_from, valid_to)` as-of join, always.
- **`status = 'active'` means *no result yet*.** It is every patient's first
  status, held from arrival until something replaces it: triage in A&E for an
  emergency (`in_ed`), and for the others the clinic appointment kept or
  missed, the review after an operation or the start of cancer treatment. No
  patient goes back to it. It is not "the row is live", not "currently an
  inpatient", and not "under no care": a patient waiting for an operation is
  `active`.
- **Milestone facts are milestone-grain.** `COUNT(*)` on
  `fact_emergency_care` counts milestones (34,159), not attendances
  (8,540): count distinct `(patient_id, pathway_number)`, or filter one
  `milestone` per pass.
- **An operation is two milestone rows.** Each operation records two
  `surgery_performed` events at one instant, one naming the procedure
  (`fact_procedure`) and one the theatre (`fact_operation`), and each
  pre-op assessment two `pre_op_assessment` events: 3,494
  `surgery_performed` rows are 1,747 operations. Count distinct
  `(patient_id, pathway_number)` for operations. The filled key tells the
  pair apart: an operation's theatre row has
  `fact_surgical_pathway.theatre_id` (1,747), its procedure row
  `fact_surgical_pathway.procedure_id` (1,747); a pre-op assessment's
  procedure pick has `procedure_id` (1,876), the assessment itself neither
  (1,876). `surgeon_assigned` and `recovery_started` rows fill neither.
- **Catalogue facts are one row per item used.**
  `fact_medication_administration` carries 5,889 rows over 2,843 spells (several medicines per
  `medication_administered` event); its `event_id` joins
  `fact_admitted_care.event_id`, not a spell key. `dim_clinical_event` is
  there to carry each event's own number, the one the app database uses, to
  all the care facts.
- **A procedure is named twice.** `fact_procedure` carries one row per naming:
  3,623 = 1,876 planned (`pre_op_assessment`) + 1,747 performed
  (`surgery_performed`). Income over bridge rows without the milestone
  filter more than doubles (15,574,960 vs 7,460,780 in tariff). The same
  holds for `fact_surgical_pathway.procedure_id`: it is filled on the
  pre-op's procedure pick as well as on the operation's procedure row, so
  keep `milestone = 'surgery_performed'`.
- **Interval facts fan out.** `fact_pathway_state`,
  `fact_ward_stay`, `fact_consultant_allocation`, `fact_consultant_caseload`,
  `fact_specialty_queue_wait`, `fact_patient_status` and `fact_hai_status`
  are interval tables: joining
  one to an event without the full three-predicate interval join (`key
  match AND event >= entered AND (exited IS NULL OR event < exited)`)
  multiplies rows.
- **Open intervals are `NULL`-ended, and that is information.** A stay
  with no `fact_ward_stay.left_at` is still in its bed at the extract's end. Dropping
  `NULL` ends from the census understates recent months; readmission and
  FDS/DM01 clocks near the extract edge are right-censored — the pack must
  state its cutoff.
- **Theatre sessions are a published figure, not a cap.** Unlike a ward's
  beds, nothing holds a theatre to `dim_theatre.sessions_per_day`. In this
  extract no theatre-day goes over it (THTR_001 reaches its 2 on 69
  days, the others never), so utilisation tops out at 100%; that is how
  the operations fell, not a limit the data enforces, so a utilisation
  query must not cap at 100% or treat a figure above it as an error.
- **Text that looks numeric.** `dim_patient.comorbidity_count` is `VARCHAR`,
  because its top band is `4_plus`: do not average it.
- **`fact_fft_response` records changes of answer, not answers.** It is
  the patient's `fft_outcome` history, which records a value only when it
  differs from the one before. Here every patient is invited once (1,866
  invitations, 1,866 patients), so each answer is a change and the counts
  agree: the survey journey has 1,861 outcomes (`responded` +
  `no_response` on the fft_survey rows of `fact_pathway_state`) and the
  fact has 1,861, each at a survey outcome's instant; the other 5
  invitations have no outcome yet at the extract's end. Do not read the
  agreement as one row per answer: were a patient surveyed again and gave
  the same answer, the repeat would leave no row.
- **Three clinic books, three dimensions, one fk each.** A booking
  (`fact_booking`) names exactly one of `fact_booking.outpatient_clinic_id`,
  `fact_booking.cancer_clinic_id` or `fact_booking.operating_list_id`; the
  other two are NULL. The clinic ids are each book's own record index, 0
  to 4, so `outpatient_clinic_id = 1` and `cancer_clinic_id = 1` are
  different diaries: join each fk to its own dimension, never the three
  dimensions to each other on id.
- **Bookings and clinic events are different systems that reconcile.**
  `fact_booking` spans all three books. Its outpatient-clinic slice (4,323
  attended / 1,012 no-show) matches `fact_outpatient`'s `appointment_attended`
  / `appointment_dna` exactly; its cancer-clinic attendances (2,319) match
  `cancer_first_seen`; its operating-list attendances (1,747) match the
  operations (distinct `surgery_performed` passes, see above). Comparing whole-table counts across the two
  "systems" is a scope error, not a data gap.
- **Respiratory medicine's extra sessions are in no table.** Specialty 340
  runs extra cancer clinics and operating lists from 2023-04-01 and extra
  outpatient clinics from 2023-08-01, to the end of the data, and its booking
  waits shorten in the months after each, until a winter lengthens them again.
  The tables show the shorter waits and not the cause: a query over
  `fact_booking` finds the change, this line dates it.
- **A booking's slot can lie past the calendar.** `fact_booking.status` is
  the status at the extract's end, and every one of the 179 bookings still
  `confirmed` opens after it (up to 2026-07-07). `fact_booking.opening_at`
  therefore has no date key: a list of months built from it runs months past
  `dim_date`, and a join from it to `dim_date` drops 174 of the 179. The
  other 5 open on 2025-12-31, the calendar's last day.

## How to read these tables

This is a star schema. Fact tables record what happened; dimension tables describe who, what and where. A column marked "joins" holds the key of the table it names: join on the two being equal.

**Fact tables** hold one row per thing that happened, with the keys, times and amounts that belong to it.

**Facts over time** hold one row per stretch of time: a stay, a wait, a status held. Where the table gives an end, it is NULL while the stretch is still open. Where a description says "currently", read it as during that row's own stretch.

**Dimension tables** hold one row per person, place or thing, with its latest values.

**Dimensions with history** hold one row per *version*. When a tracked value changed, the old version ended and a new one began, so one key appears on several rows. Joining on the key alone matches every version and counts each fact more than once. Pick one version:

- the latest values: keep the rows whose end column is NULL (`dim_patient.valid_to`). That is the last version in the data, not today's;
- the values at the time of the fact: keep the version that began at or before the fact's time (`dim_patient.valid_from`) and had not ended by then.

**The calendar** (`dim_date`) holds one row per day. A column that joins it holds the key of one day.

A list of values under a column is everything the column can hold, and a list of joins is everything it can point at. Some may not occur.

## Tables

| Table | Type | Rows |
| --- | --- | --- |
| [`dim_patient`](#dim_patient) | Dimension with history | 51209 |
| [`dim_consultant`](#dim_consultant) | Dimension | 33 |
| [`dim_ward`](#dim_ward) | Dimension | 10 |
| [`dim_theatre`](#dim_theatre) | Dimension | 5 |
| [`dim_diagnostic_test`](#dim_diagnostic_test) | Dimension | 12 |
| [`dim_procedure`](#dim_procedure) | Dimension | 30 |
| [`dim_medication`](#dim_medication) | Dimension | 10 |
| [`dim_outpatient_clinic`](#dim_outpatient_clinic) | Dimension | 5 |
| [`dim_cancer_clinic`](#dim_cancer_clinic) | Dimension | 5 |
| [`dim_operating_list`](#dim_operating_list) | Dimension | 5 |
| [`dim_specialty_queue`](#dim_specialty_queue) | Dimension | 12 |
| [`dim_clinical_event`](#dim_clinical_event) | Dimension | 119757 |
| [`fact_patient_intake`](#fact_patient_intake) | Fact | 17333 |
| [`fact_emergency_care`](#fact_emergency_care) | Fact | 34159 |
| [`fact_admitted_care`](#fact_admitted_care) | Fact | 16622 |
| [`fact_outpatient`](#fact_outpatient) | Fact | 10699 |
| [`fact_diagnostics`](#fact_diagnostics) | Fact | 15872 |
| [`fact_cancer_pathway`](#fact_cancer_pathway) | Fact | 9186 |
| [`fact_surgical_pathway`](#fact_surgical_pathway) | Fact | 10869 |
| [`fact_post_discharge`](#fact_post_discharge) | Fact | 2735 |
| [`fact_fft`](#fact_fft) | Fact | 1866 |
| [`fact_medication_administration`](#fact_medication_administration) | Fact over time | 5889 |
| [`fact_diagnostic_test`](#fact_diagnostic_test) | Fact over time | 10585 |
| [`fact_procedure`](#fact_procedure) | Fact over time | 3623 |
| [`fact_operation`](#fact_operation) | Fact over time | 1747 |
| [`fact_waiting_list_deterioration`](#fact_waiting_list_deterioration) | Fact | 416 |
| [`fact_booking`](#fact_booking) | Fact | 9580 |
| [`fact_ward_stay`](#fact_ward_stay) | Fact over time | 2843 |
| [`fact_consultant_allocation`](#fact_consultant_allocation) | Fact over time | 13130 |
| [`fact_consultant_caseload`](#fact_consultant_caseload) | Fact over time | 26047 |
| [`fact_specialty_queue_wait`](#fact_specialty_queue_wait) | Fact over time | 42 |
| [`fact_patient_status`](#fact_patient_status) | Fact over time | 46614 |
| [`fact_hai_status`](#fact_hai_status) | Fact over time | 15445 |
| [`fact_fft_response`](#fact_fft_response) | Fact | 1861 |
| [`fact_pathway_state`](#fact_pathway_state) | Fact over time | 187135 |
| [`dim_date`](#dim_date) | Calendar | 1096 |

### dim_patient

One row per version of a patient: a new version opens whenever status, admission_count, hai_status or a referral flag changes.

One row per version, from `valid_from` until `valid_to` (NULL on the latest).

- `patient_id` (VARCHAR): The record's own reference code.
- `full_name` (VARCHAR): Patient's full display name (forename followed by surname).
- `birth_date` (DATE): Patient's date of birth, consistent with the recorded age.
- `age_at_first_contact` (BIGINT): The patient's age in years when they first came to the trust.
- `gender_code` (VARCHAR): NHS administrative sex code: 1 male, 2 female. Every obstetric patient is female. Values: `1`, `2`.
- `ethnic_category` (VARCHAR): NHS ethnic category code (a letter from A to Z). Values: `A`, `B`, `C`, `D`, `H`, `J`, `K`, `L`, `M`, `N`, `P`, `S`, `Z`.
- `imd_decile` (BIGINT): Index of Multiple Deprivation decile of the patient's home area: 1 the most deprived, 10 the least. Values: `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`, `9`, `10`.
- `gp_practice_code` (VARCHAR): Code of the patient's GP practice. Values: `G82001`, `G82014`, `G82027`, `G82035`, `G82048`, `G82056`, `G82072`, `G82089`.
- `primary_condition` (VARCHAR): The condition the patient presented with. Values: `cardiac`, `respiratory`, `ortho`, `neuro`, `GI`, `infectious`, `obstetric`.
- `comorbidity_count` (VARCHAR): Number of significant conditions the patient has besides the main one: 0 to 3, or 4_plus. Values: `0`, `1`, `2`, `3`, `4_plus`.
- `frailty_band` (VARCHAR): Frailty category: fit, mild, moderate or severe. Values: `fit`, `mild`, `moderate`, `severe`.
- `pathway_type` (VARCHAR): The care route the patient came in on: emergency, elective, cancer or surgical. Values: `emergency`, `elective`, `cancer`, `surgical`.
- `status` (VARCHAR): Where the patient currently is in their care, for example in_ed, admitted, discharged or deceased. The history of this column traces the patient's path through the trust.
  - `active`: Every patient's first status, until their care has a first result: triage in A&E, a clinic appointment kept or missed, the review after an operation, or the start of cancer treatment.
  - `in_ed`
  - `discharged`
  - `admitted`
  - `deceased`: Died in hospital during an inpatient stay.
  - `op_attended`: Attended an outpatient appointment.
  - `op_dna`: Did not attend (DNA) a booked outpatient appointment.
  - `cancer_treatment_started`
  - `post_op_review`
  - `recovered`: Recovered after discharge.
- `admission_count` (BIGINT): Number of times the patient has been admitted as an inpatient so far, readmissions included.
- `hai_status` (VARCHAR): Whether the patient carries a healthcare-associated infection: clear or colonized. Some patients arrive colonized; the others can pick it up only while on a ward. Its history shows when a patient became colonized. Values: `clear`, `colonized`.
- `surgical_referred` (BOOLEAN): Whether the patient has ever been listed for surgery.
- `cancer_referred` (BOOLEAN): Whether the patient has ever been referred to a cancer clinic.
- `valid_from` (TIMESTAMP): When this version took effect.
- `valid_to` (TIMESTAMP): When this version stopped being current; NULL while it is.
- `valid_from_date_key` (INTEGER, joins `dim_date.date_key`): The day this version began, as `yyyymmdd`.

### dim_consultant

A senior doctor. A consultant looks after a limited number of patients at once, across A&E, inpatient stays and surgery. Patients wait when every consultant of the specialty is fully occupied, the most clinically urgent first. General medicine runs a thin rota: its patients can wait up to about four days for a consultant, the least urgent longest. The trust has no neurology consultants: general medicine looks after its neurology patients and operates on them. Obstetric patients have obstetric consultants of their own.

- `consultant_id` (VARCHAR): The record's own reference code.
- `consultant_code` (VARCHAR): The consultant's code in the trust's staff records.
- `main_specialty_code` (VARCHAR): NHS main specialty code of the consultant.
- `grade` (VARCHAR): The consultant's seniority grade. Values: `consultant`, `senior`.
- `quality_rating` (DOUBLE): Quality score of the consultant's outcomes, from 0 to 1.
- `case_capacity` (BIGINT): How many patients this consultant can carry at once (A&E attendances, inpatient spells and operations together).

### dim_ward

An inpatient ward, with a ward type and a number of beds. An admitted patient holds a bed on a ward of their specialty (an obstetric patient on general medicine's) from admission to discharge or death; when every such ward is full they wait for a bed, sickest first.

- `ward_id` (VARCHAR): The record's own reference code.
- `ward_code` (VARCHAR): The ward's code.
- `name` (VARCHAR): Ward's display name.
- `main_specialty_code` (VARCHAR): Code of the specialty the ward serves.
- `ward_type` (VARCHAR): Type of ward.
  - `general`
  - `assessment`
  - `icu_hdu`: Intensive care or high dependency.
  - `step_down`
- `total_beds` (BIGINT): Number of beds on the ward.
- `cost_per_bed_day_gbp` (DOUBLE): Cost of one occupied bed for one day on this ward, in pounds.
- `site_code` (VARCHAR): NHS code of the hospital site the ward is on. Values: `RXH01`, `RXH02`.

### dim_theatre

An operating theatre, with a specialty and a number of operating sessions a day.

- `theatre_id` (VARCHAR): The record's own reference code.
- `theatre_code` (VARCHAR): The theatre's code.
- `name` (VARCHAR): Theatre's display name.
- `main_specialty_code` (VARCHAR): Specialty code the theatre is listed under.
- `theatre_specialty` (VARCHAR): The surgery the theatre is fitted out for, for example orthopaedic or day_case.
- `sessions_per_day` (BIGINT): Number of operating sessions the theatre runs a day.

### dim_diagnostic_test

A diagnostic test the trust offers (X-ray, CT, MRI, bloods, ECG, ultrasound and others), with its usual turnaround and cost.

- `diagnostic_test_id` (VARCHAR): The record's own reference code.
- `test_code` (VARCHAR): The test's code.
- `name` (VARCHAR): Diagnostic test's display name.
- `main_specialty_code` (VARCHAR): Specialty code the test belongs to; empty for a test used by every specialty.
- `test_type` (VARCHAR): Type of test, for example mri, ct or xray. Values: `xray`, `ct`, `mri`, `blood`, `ecg`, `ultrasound`, `cardiology`, `other`.
- `turnaround_days` (BIGINT): Usual turnaround of the test in days, as published. The time a particular test took is in the dates of its request.
- `cost_gbp` (DOUBLE): Cost of performing the test, in pounds.

### dim_procedure

A surgical procedure, with its OPCS-4 code, case-mix group, national tariff and complexity. The catalogue lists procedures the trust's surgeons do not plan; a planned operation is one for the patient's condition.

- `procedure_id` (VARCHAR): The record's own reference code.
- `opcs4_code` (VARCHAR): OPCS-4 code of the procedure.
- `name` (VARCHAR): Procedure's display name.
- `main_specialty_code` (VARCHAR): Specialty code the procedure belongs to.
- `specialty_group` (VARCHAR): The broader clinical group the procedure belongs to, wider than its specialty. Values: `gastrointestinal`, `musculoskeletal`, `cardiac`, `general`, `respiratory`, `neurology`.
- `hrg_code` (VARCHAR): Healthcare Resource Group (HRG) code of the procedure, which groups procedures of similar cost.
- `tariff_gbp` (DOUBLE): National tariff price for the procedure's HRG, in pounds.
- `complexity` (VARCHAR): Complexity of the procedure: minor, intermediate, major or complex. Values: `minor`, `intermediate`, `major`, `complex`.

### dim_medication

A medication on the trust's approved list, with its drug class and specialty.

- `medication_id` (VARCHAR): The record's own reference code.
- `medication_code` (VARCHAR): The medication's code.
- `name` (VARCHAR): Medication's display name.
- `main_specialty_code` (VARCHAR): Specialty code the medication is used in.
- `specialty_group` (VARCHAR): The broader clinical group the medication belongs to, wider than its specialty. Values: `gastrointestinal`, `musculoskeletal`, `cardiac`, `general`, `respiratory`, `neurology`.
- `drug_class` (VARCHAR): Therapeutic class of the drug.

### dim_outpatient_clinic

One row per specialty outpatient clinic book (the diary routine referrals are booked into).

- `outpatient_clinic_id` (BIGINT): Numbers the records from 0, in the order they began.
- `main_specialty_code` (VARCHAR): Code of the specialty the clinic serves.

### dim_cancer_clinic

One row per specialty cancer clinic book, for urgent suspected-cancer referrals (the two-week wait, retired as a standard on 1 October 2023).

- `cancer_clinic_id` (BIGINT): Numbers the records from 0, in the order they began.
- `main_specialty_code` (VARCHAR): Code of the specialty the clinic serves.

### dim_operating_list

One row per specialty elective operating-list book.

- `operating_list_id` (BIGINT): Numbers the records from 0, in the order they began.
- `main_specialty_code` (VARCHAR): Code of the specialty the operating list serves.

### dim_specialty_queue

One row per specialty queue: the consultants of a specialty share one, and so do the wards of a specialty.

- `specialty_queue_id` (BIGINT): Numbers the records from 0, in the order they began.
- `waiting_for` (VARCHAR): What its patients wait for: consultant (a consultant of the specialty) or ward (a bed on a ward of the specialty). Values: `consultant`, `ward`.
- `main_specialty_code` (VARCHAR): Code of the specialty whose consultants or wards share this queue; joins dim_consultant.main_specialty_code or dim_ward.main_specialty_code.
- `priority_rule` (VARCHAR): The order waiting patients are taken in: priority (sickest first).
  - `fifo`: Waiters promoted in arrival order.
  - `priority`: Waiters promoted by highest declared priority, ties by earliest enqueue.
  - `preempt`: A newly-arriving higher-priority record displaces a lower-priority holder; 1-server queues only.

### dim_clinical_event

One row per clinical event a care pathway recorded: the id every care fact carries, what happened, on which pathway and when. The care facts hold the same events split by process, with their patients.

- `event_id` (BIGINT): The event's number, from 0; the same number as clinical_events.id in the app database and event_id in the live feed.
- `pathway_type` (VARCHAR): The care pathway that recorded the event. Values: `cancer_pathway`, `diagnostic_request`, `ed_attendance`, `fft_survey`, `inpatient_spell`, `outpatient_pathway`, `patient_intake`, `post_discharge_followup`, `surgical_pathway`.
- `milestone` (VARCHAR): The kind of event (ed_arrival, triage, surgery_performed, ...). Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.

### fact_patient_intake

Front-door routing: one row each time a patient is sent on to A&E, an outpatient referral, a cancer referral or surgery.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `milestone` (VARCHAR): What happened to the patient at this point of the pathway. Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_emergency_care

A&E milestones: one row per arrival, triage, assessment or diagnosis.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `milestone` (VARCHAR): What happened to the patient at this point of the pathway. Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_admitted_care

What happened during each inpatient spell, one row per milestone: the admission, the ward bed taken, specialist care started, medicines given, a safety incident, intensive care, the patient found medically fit, a delayed discharge assessed. The rows of one patient_id and pathway_number are one spell.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `milestone` (VARCHAR): What happened to the patient at this point of the pathway. Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_outpatient

Outpatient milestones: one row per referral, attendance or missed appointment (DNA).

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `milestone` (VARCHAR): What happened to the patient at this point of the pathway. Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_diagnostics

Diagnostic-request milestones: one row per test ordered, test performed or result passed to the team that asked for it.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `milestone` (VARCHAR): What happened to the patient at this point of the pathway. Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_cancer_pathway

Suspected-cancer milestones: one row per referral, first appointment, confirmed diagnosis or decision to treat. The first treatment, where the 62-day standard ends, is not among them: it is the state treatment_started in fact_pathway_state.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `milestone` (VARCHAR): What happened to the patient at this point of the pathway. Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_surgical_pathway

Elective surgery milestones: one row per pre-op assessment, surgeon assigned, operation or start of recovery. An operation and a pre-op assessment are two rows each; theatre_id and procedure_id tell them apart.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `milestone` (VARCHAR): What happened to the patient at this point of the pathway. Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `theatre_id` (VARCHAR, joins `dim_theatre.theatre_id`): The theatre an operation used; filled on one of an operation's two surgery_performed rows (the theatre row), NULL on every other row.
- `procedure_id` (VARCHAR, joins `dim_procedure.procedure_id`): The procedure picked or performed; filled on the pre_op_assessment row that picks it and on the surgery_performed row that performs it. NULL on the theatre row, on the assessment itself, and on surgeon_assigned and recovery_started.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_post_discharge

Post-discharge follow-up: one row per check on a patient at home.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `milestone` (VARCHAR): What happened to the patient at this point of the pathway. Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_fft

Friends and Family Test invitations: one row per invitation.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `milestone` (VARCHAR): What happened to the patient at this point of the pathway. Values: `intake`, `ed_arrival`, `triage`, `ed_assessment`, `ed_diagnosis`, `admission`, `ward_assignment`, `specialty_care_start`, `medication_administered`, `safety_incident`, `icu_care`, `medically_fit`, `dtoc_assessment`, `referral_created`, `waiting_list_deterioration`, `appointment_attended`, `appointment_dna`, `diagnostic_ordered`, `diagnostic_performed`, `diagnostic_result_communicated`, `cancer_referral`, `cancer_first_seen`, `cancer_diagnosis_confirmed`, `cancer_treatment_decision`, `pre_op_assessment`, `surgeon_assigned`, `surgery_performed`, `recovery_started`, `post_discharge_check`, `fft_invited`.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_medication_administration

Medicines given: one row per medication picked for a spell.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `sequence_number` (BIGINT): The link's place in the order its owner's links began, from 0.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `medication_id` (VARCHAR, joins `dim_medication.medication_id`): Which `dim_medication` this row belongs to; NULL when there is none in that table.
- `administered_at` (TIMESTAMP): When the link began.
- `administered_date_key` (INTEGER, joins `dim_date.date_key`): The day of `administered_at`, as `yyyymmdd`.

### fact_diagnostic_test

Tests ordered and performed: one row per test on a diagnostic order, and one more when it is performed.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `sequence_number` (BIGINT): The link's place in the order its owner's links began, from 0.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `diagnostic_test_id` (VARCHAR, joins `dim_diagnostic_test.diagnostic_test_id`): Which `dim_diagnostic_test` this row belongs to; NULL when there is none in that table.
- `recorded_at` (TIMESTAMP): When the link began.
- `recorded_date_key` (INTEGER, joins `dim_date.date_key`): The day of `recorded_at`, as `yyyymmdd`.

### fact_procedure

Procedures planned and performed: one row when a pre-op assessment picks the procedure, and one more when the operation performs it.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `sequence_number` (BIGINT): The link's place in the order its owner's links began, from 0.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `procedure_id` (VARCHAR, joins `dim_procedure.procedure_id`): Which `dim_procedure` this row belongs to; NULL when there is none in that table.
- `recorded_at` (TIMESTAMP): When the link began.
- `recorded_date_key` (INTEGER, joins `dim_date.date_key`): The day of `recorded_at`, as `yyyymmdd`.

### fact_operation

One row per operation, with the patient and the theatre it used.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `sequence_number` (BIGINT): The link's place in the order its owner's links began, from 0.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `theatre_id` (VARCHAR, joins `dim_theatre.theatre_id`): Which `dim_theatre` this row belongs to; NULL when there is none in that table.
- `used_at` (TIMESTAMP): When the link began.
- `used_date_key` (INTEGER, joins `dim_date.date_key`): The day of `used_at`, as `yyyymmdd`.

### fact_waiting_list_deterioration

Deteriorations while waiting: one row each time a waiting patient's condition worsened, on a cancer, outpatient or surgical waiting list.

- `event_id` (BIGINT, joins `dim_clinical_event.event_id`): Which `dim_clinical_event` this row belongs to; NULL when there is none in that table.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway` (VARCHAR): The waiting list's pathway: cancer_pathway, outpatient_pathway or surgical_pathway. Values: `cancer_pathway`, `diagnostic_request`, `ed_attendance`, `fft_survey`, `inpatient_spell`, `outpatient_pathway`, `patient_intake`, `post_discharge_followup`, `surgical_pathway`.
- `pathway_number` (BIGINT): Which time through this pathway it is for the patient, from 1; patient_id, the pathway and pathway_number together name one attendance, spell or referral.
- `occurred_at` (TIMESTAMP): When the record began. It never changes.
- `occurred_date_key` (INTEGER, joins `dim_date.date_key`): The day of `occurred_at`, as `yyyymmdd`.

### fact_booking

One row per appointment booking against an outpatient clinic, a cancer clinic or an operating list.

- `booking_id` (BIGINT): The booking's number, from 0; the same number as appointments.id in the app database.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `outpatient_clinic_id` (BIGINT, joins `dim_outpatient_clinic.outpatient_clinic_id`): Which `dim_outpatient_clinic` this row belongs to; NULL when there is none in that table.
- `cancer_clinic_id` (BIGINT, joins `dim_cancer_clinic.cancer_clinic_id`): Which `dim_cancer_clinic` this row belongs to; NULL when there is none in that table.
- `operating_list_id` (BIGINT, joins `dim_operating_list.operating_list_id`): Which `dim_operating_list` this row belongs to; NULL when there is none in that table.
- `requested_at` (TIMESTAMP): When the appointment was asked for and booked.
- `requested_date_key` (INTEGER, joins `dim_date.date_key`): The day of `requested_at`, as `yyyymmdd`.
- `opening_at` (TIMESTAMP): The appointment slot assigned. 179 bookings still confirmed at the end of the data open after it (up to July 2026), so this column has no dim_date key.
- `status` (VARCHAR): The booking's status at the end of the data (attended, no_show or still confirmed); the earlier statuses it passed through are not in this table.
  - `confirmed`: The booking holds a live reserved opening, pending attend.
  - `attended`: The subject attended the confirmed opening (terminal).
  - `no_show`: The subject drew a no-show at the confirmed opening; the slot is wasted, not returned (terminal).
  - `cancelled`: The booking was released before attend by an explicit cancel (terminal).
  - `reneged`: The booking was released before attend because the subject's patience expired (terminal).
  - `supply_cancelled`: The booking's opening was cut by a cancel_rebook resolution on its booking-capacity row and rebooked to a successor (terminal).
  - `supply_forfeited`: The booking's opening was cut by a forfeit resolution on its booking-capacity row with no successor (terminal).

### fact_ward_stay

One row per bed held: a spell takes a bed on a ward of its specialty and keeps it to discharge or death.

- `ward_id` (VARCHAR, joins `dim_ward.ward_id`): Which `dim_ward` this row belongs to; NULL when there is none in that table.
- `sequence_number` (BIGINT): The link's place in the order its owner's links began, from 0.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `priority` (BIGINT): The patient's clinical priority, 1 to 5: when every bed of the specialty is taken, the queue gives the next free bed to the highest (sickest first).
- `assigned_at` (TIMESTAMP): When the link began.
- `assigned_date_key` (INTEGER, joins `dim_date.date_key`): The day of `assigned_at`, as `yyyymmdd`.
- `left_at` (TIMESTAMP): When the bed was freed (discharge or death); NULL while the patient is still in it at the end of the data.

### fact_consultant_allocation

One row per hold of a consultant by a patient: an A&E attendance, an inpatient spell or an operation.

- `consultant_id` (VARCHAR, joins `dim_consultant.consultant_id`): Which `dim_consultant` this row belongs to; NULL when there is none in that table.
- `sequence_number` (BIGINT): The link's place in the order its owner's links began, from 0.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `allocation_reason` (VARCHAR): What the consultant was taken for: ed_triage (an A&E attendance, from arrival on), inpatient_admission (an inpatient spell, from admission on) or operation.
- `priority` (BIGINT): The patient's clinical priority, 1 to 5 (5 the sickest).
- `slots_held` (BIGINT): How many of the consultant's places the patient takes up.
- `allocated_at` (TIMESTAMP): When the link began.
- `allocated_date_key` (INTEGER, joins `dim_date.date_key`): The day of `allocated_at`, as `yyyymmdd`.
- `released_at` (TIMESTAMP): When the consultant was released; NULL while the hold is still open at the end of the data.

### fact_consultant_caseload

One row per interval over which a consultant carried a constant number of patients.

- `consultant_id` (VARCHAR, joins `dim_consultant.consultant_id`): Which `dim_consultant` this row belongs to; NULL when there is none in that table.
- `caseload` (BIGINT): How many patients the consultant carried over this interval; compare it with dim_consultant.case_capacity.
- `entered_at` (TIMESTAMP): When the value took effect. It holds until the next change.
- `entered_date_key` (INTEGER, joins `dim_date.date_key`): The day of `entered_at`, as `yyyymmdd`.
- `exited_at` (TIMESTAMP): When the caseload next changed; NULL on the interval still open at the end of the data.

### fact_specialty_queue_wait

One row per wait: a patient queued for a consultant or a bed of a specialty while every one of them was taken.

- `specialty_queue_id` (BIGINT, joins `dim_specialty_queue.specialty_queue_id`): Which `dim_specialty_queue` this row belongs to; NULL when there is none in that table.
- `sequence_number` (BIGINT): The link's place in the order its owner's links began, from 0.
- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `allocation_reason` (VARCHAR): What the patient waited for: a consultant for an inpatient_admission or an operation (the same word as the fact_consultant_allocation row the wait ends in), or a ward_bed.
- `priority` (BIGINT): The patient's clinical priority when they joined the queue, 1 to 5; the highest is taken first (sickest first).
- `enqueued_at` (TIMESTAMP): When the link began.
- `enqueued_date_key` (INTEGER, joins `dim_date.date_key`): The day of `enqueued_at`, as `yyyymmdd`.
- `left_at` (TIMESTAMP): When the patient got the consultant or the bed; NULL while still waiting at the end of the data.
- `acquired_delay_ns` (BIGINT): How long the patient waited on after getting the consultant or the bed, before care went ahead, in nanoseconds: divide by 60e9 for minutes. 0 for a bed and for an operation. It is not in minutes because no other delay is a whole number of them. [nanoseconds]

### fact_patient_status

One row per interval a patient held one care-status label.

- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `status` (VARCHAR): The value that took effect.
- `entered_at` (TIMESTAMP): When the value took effect. It holds until the next change.
- `entered_date_key` (INTEGER, joins `dim_date.date_key`): The day of `entered_at`, as `yyyymmdd`.
- `exited_at` (TIMESTAMP): When the status next changed; NULL on the interval still open at the end of the data.

### fact_hai_status

One row per interval a patient held one healthcare-associated-infection status (clear or colonized).

- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `hai_status` (VARCHAR): The value that took effect.
- `entered_at` (TIMESTAMP): When the value took effect. It holds until the next change.
- `entered_date_key` (INTEGER, joins `dim_date.date_key`): The day of `entered_at`, as `yyyymmdd`.
- `exited_at` (TIMESTAMP): When the status next changed; NULL on the interval still open at the end of the data.

### fact_fft_response

One row per Friends and Family Test outcome recorded: a score, or no_response.

- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `outcome` (VARCHAR): The value that took effect.
- `recorded_at` (TIMESTAMP): When the value took effect. It holds until the next change.
- `recorded_date_key` (INTEGER, joins `dim_date.date_key`): The day of `recorded_at`, as `yyyymmdd`.

### fact_pathway_state

One row per interval a patient held one state of one care pathway: (patient_id, pathway_type, pathway_number) is one pass through a pathway (one attendance, spell or referral), and a care fact joins it on patient_id and pathway_number plus the pathway its milestones belong to.

- `patient_id` (VARCHAR, joins `dim_patient.patient_id` (one row per version)): Which `dim_patient` this row belongs to; NULL when there is none in that table.
- `pathway_type` (VARCHAR): Which of the record's processes this row is about.
  - `patient_intake`: A new patient's arrival at the trust and the pathway they go to: emergency, elective outpatient, cancer or surgical.
  - `ed_attendance`: An A&E (emergency department) attendance: arrival, triage, assessment, diagnosis, then either discharge home or admission to a ward.
  - `inpatient_spell`: An inpatient hospital stay from admission through ward care (and possible ICU escalation or death) to medically-fit, any delayed transfer of care, and discharge.
  - `outpatient_pathway`: An elective outpatient referral: wait for a clinic appointment, then either attend or do-not-attend (DNA).
  - `diagnostic_request`: A diagnostic test ordered during an A&E or outpatient episode: scheduled, performed, reported and the result passed on.
  - `cancer_pathway`: A suspected-cancer pathway: urgent referral, first appointment, diagnosis, decision to treat and start of treatment. Two NHS standards time it: 62 days from the referral to the first treatment, and 31 days from the decision to treat to that treatment. The two-week wait, from the referral to the first appointment, was a standard too until it was removed on 1 October 2023.
  - `surgical_pathway`: An elective surgical pathway: pre-operative assessment, wait for an operating-list slot, the operation itself, and recovery to post-op review.
  - `post_discharge_followup`: Follow-up after an inpatient discharge: a check at home that ends in recovery or in an emergency readmission.
  - `fft_survey`: The Friends and Family Test: a discharged patient is invited once to rate their care, and either answers with a score or does not answer.
- `pathway_number` (BIGINT): Which time through the process: 1 for the first, one more each time it starts again.
- `state` (VARCHAR): The state the record was in for this stretch of time.
  - `routing`: Newly arrived; not yet on a care pathway.
  - `routed_emergency`: Routed to the emergency (A&E) pathway.
  - `routed_elective`: Routed to the elective outpatient pathway.
  - `routed_cancer`: Routed to the suspected-cancer pathway.
  - `routed_surgical`: Routed to the elective surgical pathway.
  - `arrived`: Arrived in A&E, waiting for an emergency doctor to triage them.
  - `triaged`: Triaged in A&E; awaiting clinical assessment.
  - `assessed`: Assessed by the emergency team; awaiting a diagnosis and any diagnostic tests.
  - `diagnosed`: Diagnosed in A&E; a decision is made to discharge home or admit.
  - `discharged_home`: Discharged home from A&E.
  - `admitted`: Admitted from A&E to an inpatient bed.
  - `admission_triage`: Admitted patient being booked in and matched to a specialty consultant, waiting if the specialty is full.
  - `awaiting_bed`: Admitted under a consultant and waiting for a bed on a ward of their specialty; a patient whose specialty's wards are all full waits here, sickest first.
  - `ward_assignment`: Allocated to a bed on an inpatient ward.
  - `specialty_care`: Receiving inpatient care from the specialty.
  - `icu_care`: In intensive care.
  - `medically_fit`: Medically fit for discharge; either sent home or held by a delayed transfer of care.
  - `dtoc_assessment`: Medically fit but waiting for community or social care to be arranged (a delayed transfer of care).
  - `inpatient_discharged`: Discharged from the inpatient ward.
  - `deceased`: Died in hospital during the inpatient stay.
  - `referred`: Referred by a GP to an outpatient clinic.
  - `awaiting_clinic_slot`: Referral accepted; being matched to the clinic of the patient's specialty.
  - `awaiting_clinic_slot_cardiac`: Waiting for a cardiac outpatient clinic slot (specialty 320).
  - `awaiting_clinic_slot_respiratory`: Waiting for a respiratory outpatient clinic slot (specialty 340).
  - `awaiting_clinic_slot_infectious`: Waiting for an infectious outpatient clinic slot (specialty 340).
  - `awaiting_clinic_slot_gi`: Waiting for a GI outpatient clinic slot (specialty 301).
  - `awaiting_clinic_slot_ortho`: Waiting for an ortho outpatient clinic slot (specialty 110).
  - `awaiting_clinic_slot_neuro`: Waiting for a neuro outpatient clinic slot (specialty 300).
  - `awaiting_clinic_slot_obstetric`: Waiting for an obstetric outpatient clinic slot (specialty 300).
  - `attended`: Attended the outpatient appointment.
  - `dna`: Did not attend (DNA) the booked appointment, wasting the slot.
  - `attended_done`: Outpatient episode complete after attending.
  - `dna_done`: Outpatient episode closed after a missed appointment.
  - `scheduling`: Diagnostic test being scheduled.
  - `scheduling_deferred`: Scheduling of the test put off into a backlog.
  - `requested`: Test ordered; waiting for it to be performed.
  - `performed`: Test performed; awaiting the report.
  - `reported`: Test reported; result being communicated.
  - `result_communicated`: Diagnostic result communicated to the requesting team.
  - `referral_intake`: Urgent cancer referral being processed.
  - `referral_deferred`: Cancer referral held in a backlog before proceeding.
  - `two_week_referral`: Urgent suspected-cancer referral made; awaiting a first specialist appointment. The state is named after the two-week wait, an NHS standard until 1 October 2023.
  - `awaiting_first_appt`: Referral accepted; being matched to the cancer clinic of the patient's specialty.
  - `awaiting_first_appt_cardiac`: Waiting for a cardiac cancer clinic slot (specialty 320).
  - `awaiting_first_appt_respiratory`: Waiting for a respiratory cancer clinic slot (specialty 340).
  - `awaiting_first_appt_infectious`: Waiting for an infectious cancer clinic slot (specialty 340).
  - `awaiting_first_appt_gi`: Waiting for a GI cancer clinic slot (specialty 301).
  - `awaiting_first_appt_ortho`: Waiting for an ortho cancer clinic slot (specialty 110).
  - `awaiting_first_appt_neuro`: Waiting for a neuro cancer clinic slot (specialty 300).
  - `awaiting_first_appt_obstetric`: Waiting for an obstetric cancer clinic slot (specialty 300).
  - `first_seen`: Seen by the specialist for the first time.
  - `diagnosis_confirmed`: Cancer diagnosis confirmed.
  - `treatment_decision`: Treatment decision made (decision-to-treat).
  - `treatment_started`: Cancer treatment started.
  - `pre_op_assessment`: Pre-operative assessment; the procedure is planned and the patient is listed for surgery.
  - `awaiting_surgeon`: Listed for surgery; being matched to the operating list of the patient's specialty.
  - `awaiting_surgeon_cardiac`: Waiting for a cardiac operating list slot (specialty 320).
  - `awaiting_surgeon_respiratory`: Waiting for a respiratory operating list slot (specialty 340).
  - `awaiting_surgeon_infectious`: Waiting for an infectious operating list slot (specialty 340).
  - `awaiting_surgeon_gi`: Waiting for a GI operating list slot (specialty 301).
  - `awaiting_surgeon_ortho`: Waiting for an ortho operating list slot (specialty 110).
  - `awaiting_surgeon_neuro`: Waiting for a neuro operating list slot (specialty 300).
  - `awaiting_surgeon_obstetric`: Waiting for an obstetric operating list slot (specialty 300).
  - `surgery_day`: Day of surgery; a surgeon of the specialty is assigned to the operation.
  - `surgery_performed`: Operation performed in theatre.
  - `recovery`: Recovering after the operation.
  - `post_op_review`: Post-operative review; the surgical episode is complete.
  - `at_home`: Recently discharged and recovering at home; a Friends and Family Test invitation is sent.
  - `readmission_check`: Follow-up check; the patient either recovers or is readmitted.
  - `readmitting`: Being readmitted as an emergency, starting a new inpatient spell.
  - `recovered`: Recovered after discharge; the episode is closed.
  - `readmitted_recorded`: Readmission recorded; a fresh inpatient spell is underway.
  - `invited`: Invited to complete the Friends and Family Test after discharge.
  - `responded`: Responded to the survey with a satisfaction score.
  - `no_response`: Did not respond to the survey.
- `entered_at` (TIMESTAMP): When the value took effect. It holds until the next change.
- `entered_date_key` (INTEGER, joins `dim_date.date_key`): The day of `entered_at`, as `yyyymmdd`.
- `exited_at` (TIMESTAMP): When the patient left the state, or started the pathway again; NULL on the interval still open at the end of the data.
- `exited_date_key` (INTEGER, joins `dim_date.date_key`): The day of `exited_at`, as `yyyymmdd`.

### dim_date

A calendar, one row per day, keyed by `yyyymmdd`.

One row per day, 2023-01-01 to 2025-12-31.

- `date_key` (INTEGER): `year * 10000 + month * 100 + day` — the `yyyymmdd` smart key; the table's row identity and sort order
- `date` (DATE): The calendar date
- `year` (INTEGER): Calendar year
- `quarter` (INTEGER): 1–4
- `month` (INTEGER): 1–12
- `day` (INTEGER): Day of month, 1–31
- `day_of_week` (INTEGER): ISO weekday, 1 = Monday … 7 = Sunday
- `day_of_year` (INTEGER): 1–366
- `iso_year` (INTEGER): ISO-8601 week-numbering year (differs from `year` around the new year)
- `iso_week` (INTEGER): ISO-8601 week number, 1–53, within `iso_year`
- `month_name` (VARCHAR): English month name (`January` … `December`)
- `day_name` (VARCHAR): English weekday name (`Monday` … `Sunday`)
- `is_weekend` (BOOLEAN): `day_of_week >= 6`

This is synthetic data, made with fabulexa-forge, which wrote this file with it. `dimensional-dimensional-manifest.json` holds the same facts for tools, with the settings that made this dataset.
