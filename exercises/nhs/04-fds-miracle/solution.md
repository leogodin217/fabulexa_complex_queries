# PACK-104 — solution

## The bug

The added filter

```sql
      and cancer_episode.diagnosed_at is not null
```

is a **denominator exclusion**, not a no-op. The FDS definition (header
contract and spec.md both state it) is: *a pathway never diagnosed stays in the
denominator as a breach.* 11 of the 2,269 referrals the standard reports on
have no diagnosis when the extract ends. Every one of them was referred at
least 28 days earlier, some as many as 40, so every one has already missed the
standard. The filter silently removes them from the denominator while the
numerator (diagnosed within 672 hours) is untouched — so the percentage can
only go up, and it goes up in exactly the months everybody is looking at: the
older referrals have all been diagnosed by now, so the patients still waiting
are all in the two newest ones. November 2025: 62.16% → 68.66%, seven patients
gone from 74. December, with only six referrals old enough to report, loses
four of them: 16.67% → 50.00%. The trust looks like it gained six points; it
didn't.

This is the classic survivorship edit: "rows with NULL clocks have nothing
to measure" conflates *no reading yet* with *out of scope*. The patient who is
still waiting is precisely who the standard exists to count.

(Contrast with the cutoff that is already there: referrals within 672 hours
of the extract end are excluded from **both** sides, with a stated reason —
their clock could not have run its course. That is censoring, declared.
The buggy filter excludes from one side only, undeclared.)

## The fix

Delete the two added lines; the aggregate's `left join`-shaped NULLs
(`diagnosed_at is null`) simply fail the `<= referred_at + 672 hours` filter in the
numerator and stay in `count(*)`:

```sql
    where cancer_episode.referred_at <= activity_window.extract_end - interval 672 hour
    group by 1
```

## Why it was silent

Same shape, every month still populated, values in range — only 2 monthly
rows change, both upward, which reads as good news. Only the comparison with
the known-good pack (or with the trust's own sense of reality) exposes it.

## Verify

```bash
scripts/check-pack.sh nhs exercises/nhs/reference/performance_pack.sql exercises/nhs/04-fds-miracle/query.sql
```

2 rows differ before the fix; `EQUAL` after.
