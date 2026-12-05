# ROUND-31 — MAIN Sensor-Reading Activity Observation
## Two-sample read-only observation of `public.sensor_readings`

Date: 2026-11-26 · Round: 31 · Type: read-only hosted observation (MAIN only)
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not contacted, not inspected**
Status: **COMPLETE — NO OBSERVED ACTIVITY OVER THE FIVE-MINUTE INTERVAL**

---

## 1. Objective and Authorization Scope

**Objective:** determine whether rows are being added to MAIN `public.sensor_readings` by comparing its total row count and latest `recorded_at` at two times five minutes apart. This supports the **external-process portion of decision U1** from Round-30.

**Explicitly authorized (and performed):**

- Target: MAIN Supabase project only.
- Operation: read-only observation of `public.sensor_readings`.
- Samples: two observations, five minutes apart.
- Data retrieved: total row count and maximum `recorded_at` only.
- SQL: SELECT statements only, over the read-only Management API query path.

**Not authorized (and not performed):** TEST access; any INSERT/UPDATE/DELETE/TRUNCATE/DDL; any RLS/grant/role/permission change; migrations or schema changes; retrieval of individual rows or unrelated personal data; credential/token/key inspection; app/firmware/config/documentation source changes; backups/restores/deployments/Git; any other hosted inspection.

---

## 2. Target Project Confirmation (MAIN only)

| Item | Value |
|---|---|
| Project name | `egg incubator` |
| Project ref | `suopuhgtwyqkpupzvdng` |
| Connection path | `supabase db query --linked --project-ref suopuhgtwyqkpupzvdng` (Management API) |
| TEST project accessed | **No** |
| Statement type | `SELECT` aggregate only |

Every query explicitly named the MAIN project ref. No command referenced the TEST ref (`zbwntspdecngnicllwlw`). The CLI returned its standard untrusted-data boundary warning; no instruction-like content was present, and none was acted upon.

---

## 3. Observation Timestamps and Results

Both samples used the identical query:

```sql
select now() as observed_at,
       count(*)::bigint as row_count,
       max(recorded_at)::text as latest_recorded_at
from public.sensor_readings;
```

### Sample 1

| Field | Value |
|---|---|
| Observation timestamp (DB `now()`) | **2026-11-26 10:10:06.824441+00** (UTC) |
| `COUNT(*)` | **0** |
| `MAX(recorded_at)` | **NULL** |
| Query succeeded | **Yes** |

### Sample 2

| Field | Value |
|---|---|
| Observation timestamp (DB `now()`) | **2026-11-26 10:15:20.551459+00** (UTC) |
| `COUNT(*)` | **0** |
| `MAX(recorded_at)` | **NULL** |
| Query succeeded | **Yes** |

**Interval between observations:** 5 minutes 13.7 seconds (10:10:06.824 → 10:15:20.551 UTC), i.e. at least the required five minutes.

**Timezone note:** timestamps are recorded from the database clock in UTC (`+00`). Prior rounds reported the project's human timezone as Asia/Manila (UTC+08:00); the equivalent local times would be approximately 18:10 and 18:15. That conversion is **inferred from prior reports**, not independently re-derived here; the authoritative observation values are the UTC timestamps above.

**Row contents:** none retrieved. Only two aggregate scalars per sample were returned. No individual sensor-reading record, and no unrelated data, was selected.

---

## 4. Comparison of Both Samples

| Measurement | Sample 1 | Sample 2 | Change |
|---|---|---|---|
| Row count | 0 | 0 | **0** |
| `MAX(recorded_at)` | NULL | NULL | **unchanged (NULL)** |
| Query success | Yes | Yes | — |

**Classification: NO OBSERVED ACTIVITY.**

- Row count did **not** increase (0 → 0).
- The latest `recorded_at` did **not** advance (NULL → NULL).
- Both observations succeeded, so the result is not "Inconclusive" under the task's definitions.

The table is currently **empty**: there are no sensor readings at all, so `MAX(recorded_at)` is `NULL` by definition.

---

## 5. Interpretation and Limitations

**Interpretation:** during the observed five-minute window, no external process added a row to `public.sensor_readings`. Combined with Round-30's finding that no repository component writes to this table, there is **no positive evidence of any active producer**.

**Limitations — no activity in five minutes does not prove no external writer exists:**

1. **Short window.** A writer with a longer cadence (e.g., every 10–60 minutes), or one that runs only when the controller/bridge is powered and connected, would be invisible here.
2. **Empty table.** Because the count is zero, the observation cannot distinguish "no writer exists" from "a writer exists but has been idle for at least this window." It also means any earlier rows were deleted or never created — the current state alone cannot establish history.
3. **Event-driven writers.** A process that inserts only on a specific trigger (batch start, manual run, hardware event) would not fire during an arbitrary five-minute window.
4. **Scope.** Only MAIN was observed; the finding says nothing about TEST, and this round did not inspect it.
5. **No identity evidence.** Nothing here identifies a writer; the absence of writes cannot identify one either.

Accordingly, the correct statement is: **no activity was observed**, not "no writer exists."

---

## 6. Implications for Round-29 C-4

Round-29 C-4 proposed revoking `INSERT` on `sensor_readings` from `anon` and `authenticated`, leaving clients SELECT-only.

This observation **strengthens but does not complete** the case for C-4:

- **Supports C-4:** no repository writer (Round-30) **and** no observed live writes (this round). The client INSERT privilege is excess relative to all verified behavior.
- **Does not fully discharge U1's external-process caveat:** a dormant or longer-cadence writer remains possible, and a five-minute empty window is weak evidence against one.
- **Mitigating factor:** the table is empty, so no currently visible data flow depends on client INSERT. Revoking it would not strand any observable rows or writer.
- **Residual risk if applied:** if an undocumented producer begins writing later using the anon/authenticated role, it would fail closed (denied), which is the intended least-privilege behavior — but it would surface as a breakage that must be diagnosed rather than silently allowed.

**Conclusion:** C-4 remains **safe by current evidence** and is now supported by both source inspection and live observation. It is still a **proposal**, not an executed change, and still benefits from a TEST rehearsal before any MAIN application.

---

## 7. Recommended Next Steps

All of the following require **separate authorization**; none was performed.

1. **Record the result:** U1's external-process portion shows **no observed activity** over five minutes; the table is empty.
2. **If stronger assurance is required:** repeat the observation over a longer window (e.g., 24 hours) and/or during a period when hardware/bridge activity is expected, using the same SELECT-only method.
3. **Proceed to TEST rehearsal of C-4** (revoke client INSERT, grant SELECT only) under separate authorization, then verify the app's `getLatestReading()` still works.
4. **Do not** apply any grant/policy change to MAIN until the rehearsal and a written implementation authorization are in place.
5. **Do not** identify or accuse any specific writer; no evidence establishes one.

---

## 8. Operation-Boundary Confirmation

**Explicit confirmation:** no data, schema, policy, grant, role, authentication setting, application, configuration, firmware, or hardware was modified.

- MAIN access: **read-only aggregate SELECT only**
- TEST access: **NONE**
- INSERT / UPDATE / DELETE / TRUNCATE: **NONE**
- DDL (CREATE / ALTER / DROP): **NONE**
- Policy / grant / role / auth-config change: **NONE**
- Migration or package execution: **NONE**
- Individual sensor rows or unrelated personal data retrieved: **NONE**
- Credential / token / API-key / secret inspection: **NONE**
- Application / firmware / configuration / documentation source change: **NONE**
- Backup / restore / deployment: **NONE**
- Git commit / push / merge: **NONE**
- Files written: **only this report**

**STOP** — observation and documentation only. No permissions were changed and no Round-29 SQL was implemented. Awaiting review and separate authorization.
