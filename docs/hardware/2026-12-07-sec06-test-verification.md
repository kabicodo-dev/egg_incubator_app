# SEC-06 hosted state verification — 7 December 2026

Read-only checks performed 2026-12-07 using the local `.env` / `.env.test`
publishable keys against the PostgREST API. No writes, migrations, deployments
or schema changes were performed by these checks.

## Results

| Target | Finding |
| --- | --- |
| TEST (`zbwntspdecngnicllwlw`, smarthatch-test) | `incubation_sensor_readings`, `trusted_devices`, `ingest_nonces` **exist**. Anon receives HTTP 401 / 42501 "permission denied for table" — consistent with the migration's explicit anon/PUBLIC revokes (security behaving as written). |
| MAIN (`suopuhgtwyqkpupzvdng`, egg incubator / production) | `incubation_sensor_readings` **absent** (PGRST205 "Could not find the table"). SEC-06 is not applied to production. |

## Open governance question (pending Cha's clarification)

Cha's progress report `docs/security/2026-12-07-kath-sensor-ingestion-progress.md`
(cha-branch2) contains conflicting statements:

1. Migration comment cannot be edited because it "has already been applied to
   TEST (hash 0BFD9C…)" and "SEC-06 migration is applied to TEST but not to MAIN";
2. its confirmation section states "no hosted database changes, no migrations
   applied";
3. her 2026-12-06 message stated nothing had been applied to TEST or MAIN.

The independent check above confirms (1): the tables exist on TEST. Required
from Cha: exact apply date, actor, and approval basis, because hosted applies
are paused pending Kath's explicit scope (D33–D40 family). If the apply predates
2026-12-06, the 2026-12-06 status statement must be corrected in the record.

## Related state (same day, for context)

- Production `incubator_sessions` row id 5 inserted (Kath-approved, single row;
  see DECISIONS.md C04). Unrelated to SEC-06.
- Cha's `sample_id` fix, `measured_at` ordering change and Deno tests are
  **claimed but not source-verified** here; the fixed `index.ts` and test files
  were not attached to the 2026-12-07 report. Verification pending receipt.
- Deno tests remain written-but-not-executed; no Deno environment exists in
  either lane. Mocked tests do not prove RLS, transaction or exactly-once
  behavior.
- SEC-06 slice is **not** part of the current APK build (integration branch);
  it merges separately after review, and the reading feature requires the
  tables to exist in the database the app points to (currently production,
  which lacks them).
