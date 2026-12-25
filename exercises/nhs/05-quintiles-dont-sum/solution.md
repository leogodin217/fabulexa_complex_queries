# PACK-105 — solution

## The bug

The patient as-of join in `outpatient_quintile` was rewritten from the
instant-grain form to a **day-grain join on dates**:

```sql
    join dim_patient
        on dim_patient.patient_id = outpatient_resolution.patient_id
        and outpatient_resolution.occurred_date
            between cast(dim_patient.valid_from as date)
                and coalesce(cast(dim_patient.valid_to as date), date '9999-12-31')
```

`dim_patient` is SCD-2 at **timestamp** grain. 12,281 patient-days carry
more than one version (a patient can be `in_ed` and `admitted` within one
afternoon), and on a version boundary the outgoing row's `valid_to` date
**equals** the incoming row's `valid_from` date — they are the same
calendar day. A day-grain BETWEEN therefore matches an
appointment to *every version that touches that day*: usually two, sometimes
three. 5,335 resolutions fan out to 10,924 joined rows. Two is the least it can
be, because the appointment changes the record itself: about a second after it,
the patient's status becomes `op_attended` or `op_dna`, and that is a new
version on the same day. The excess is not uniform because around 254 of the
appointments the record changed once more that day, and those match three.

This is the warehouse README's "timestamp-grain" trap, stated almost word for word:
*"The window is timestamp-grain; the day is not the version... joining or
deduplicating at day grain through `*_date_key` columns collapses real
same-day versions and fans out events."* Casting the instants to dates is
the same day grain without the keys.

The quintile happens to be constant per patient, so every duplicate carries
the *same* quintile — the rates shift only because each duplicated
appointment is counted twice in its quintile's numerator and/or denominator.
Had the stratum been a changing attribute (like `status`), the day-grain
join would also have *mis-assigned* it. Both failure modes come from the
same wrong join.

## The fix

Restore the instant-grain as-of join (and drop `occurred_date` from
`outpatient_resolution`, which only the buggy join needed):

```sql
    join dim_patient
        on dim_patient.patient_id = outpatient_resolution.patient_id
        and dim_patient.valid_from <= outpatient_resolution.occurred_at
        and (dim_patient.valid_to is null or dim_patient.valid_to > outpatient_resolution.occurred_at)
```

## Why it was silent

The fan-out happens before the group-by; the output keeps its dense
2,520-row shape. The deprivation gradient survives (the duplicates carry
true quintiles), so the numbers still *look* like the story everyone
expects.

## Verify

```bash
scripts/check-pack.sh nhs exercises/nhs/reference/performance_pack.sql exercises/nhs/05-quintiles-dont-sum/query.sql
```

All 180 DNA rows differ before the fix; `EQUAL` after.
