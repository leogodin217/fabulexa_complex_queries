# PACK-107 — December occupancy collapsed; the wards say they're full

**From:** Site operations / finance, jointly
**Severity:** High — winter escalation decisions use this number
**Kind:** Bug, symptom only

This month's pack shows bed occupancy **falling** in December 2025 on every
ward group — cardiology (320) dropped from 34.27% in the last known-good run
to 22.58%, general medicine (300) from 41.94% to 31.11% — and `bed_day_cost_gbp`
fell with it. The ward sisters say December is the fullest they have been
all year, and every earlier month in the pack is untouched.

Two more observations from our own digging:

- The damage is **only in the most recent month**, and only in the two
  census-based metrics.
- The patients "missing" from the December census seem to be the ones who
  are **still here** — admitted in December and not discharged yet.

Something in the census changed in the last maintenance pass. Find it,
explain why it only bites at the end of the extract, and restore the pack.

## Acceptance

```bash
scripts/check-pack.sh nhs exercises/nhs/reference/performance_pack.sql exercises/nhs/07-empty-beds/query.sql
```

prints `EQUAL`. Full explanation in `solution.md`.
