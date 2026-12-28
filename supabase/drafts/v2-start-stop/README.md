# Start/Stop backend foundation — MAIN (`suopuhgtwyqkpupzvdng`)

> ## STATUS: LOCAL DRAFT — **NOT APPLIED** — **MAIN TARGET ONLY** —
> ## **SERVICE-ROLE ONLY** — **NOT APP-EXPOSED** — NOT APPROVED FOR EXECUTION
>
> Nothing in this directory has been executed against any hosted project. No
> migration was applied to MAIN or to `smarthatch-test`, no batch was created or
> claimed, no command was sent, no device was touched, no app screen was enabled,
> no firmware or hardware action was taken, and nothing was pushed.
>
> `01_START_STOP_FOUNDATION.sql` begins with a mechanical gate that refuses to
> run unless `smarthatch.target_ref` is exactly `suopuhgtwyqkpupzvdng` **and**
> an operator has explicitly set
> `smarthatch.start_stop_foundation_approved = 'yes'`. The gate is not an
> approval record.
>
> **Revision 2026-12-08:** Stage C was applied to MAIN before this foundation, so
> the gate now has a second, reviewed path. A catalog that already carries the
> Stage C objects is accepted **only** with
> `smarthatch.start_stop_foundation_post_stage_c = 'yes'`, and on that path the
> file proves it is MAIN (not TEST) from the protected batch-5 identity and
> requires the Stage C shape. D-01 is resolved. See section 3.

Target: **MAIN / production database** `suopuhgtwyqkpupzvdng` ("egg incubator").
Never: `smarthatch-test` (`zbwntspdecngnicllwlw`), any local review database, or
any other project. The file refuses a non-MAIN ref by name.

Base branch: `work/main-rollout-plan-20261206`.

---

## 1. Owner directive (verbatim, dated 2026-12-07)

> Start and Stop are both in scope; both outcomes are required: (1) the batch
> record is saved Completed with the hatch count, appears in History and is
> stored in the database; (2) the physical device stops after the farmer
> explicitly confirms completion. Do not auto-stop at the expected duration.
> Install the backend Start/Stop foundation now, service-role-only, on
> smarthatch-test — no production apply and no app exposure until the full chain
> is proven. Ally has agreed to add the listener but has not coded it; keep
> Start/Stop unavailable in the app until the listener, acknowledgement path and
> independent over-temperature/power review are complete.

**Scope change, same owner, 2026-12-07 (supersedes the TEST targeting above):**

> "we are using the main database already right? let's use that and not the test
> database."

Binding constraints the owner attached to that change, and how this draft meets
them:

| Owner constraint | Where it is implemented |
| --- | --- |
| Header/banner and guard logic must name MAIN and refuse any other ref | `01` section 0; this banner; the `wrong_target` message names TEST explicitly |
| Strictly additive: new tables, new functions, new indexes, new constraints on new tables only; do not alter or drop any existing object, policy, grant or ACL; do not modify existing rows | `01` creates only new names; the guard refuses to `create or replace` anything not carrying the `STARTSTOP-FOUNDATION` marker; verified by catalog diff in rehearsal |
| Functions stay `SECURITY DEFINER`, `REVOKE ALL FROM PUBLIC, anon, authenticated`, `GRANT EXECUTE TO service_role` only; no app exposure | `01` section 11 and its in-transaction postconditions; `02` asserts it from the catalog |
| Do not create or claim a batch, do not send any command, do not touch batch 5 or create id 4 | No `INSERT` into `incubator_sessions` anywhere; batch 5 is only read by verification; no dispatcher is installed |
| Reuse `trusted_devices` / `device_batch_links` for physical identity and state what happens while they are empty | `device_commands.device_id → trusted_devices.id`; `device_batch_links` is required for Start; section 7 below states the 0-row behaviour |
| Keep every `-- DECISION REQUIRED` marker and add the pre-foundation-completed-batch question | 15 markers, section 11 below; D-07 is the added one |

**What the owner asked for that this file cannot deliver by itself:** item (1) of
the directive (batch saved `Completed` with the hatch count, in History, in the
database) is **not** written by this foundation. It remains the existing
completion/result path (and Stage C's shared-result path). This file only makes
the physical Stop truth separately recordable so that (1) and (2) can never be
silently conflated. See section 12.

---

## 2. Files

| File | Purpose | Statements |
| --- | --- | --- |
| `01_START_STOP_FOUNDATION.sql` | Additive Start/Stop recording + state foundation, one transaction, self-verifying postconditions | **64** |
| `02_VERIFY_READONLY.sql` | Post-apply read-only verification + single go/no-go verdict | **18** |
| `README.md` | This file | — |
| `REHEARSAL.md` | Local PGlite rehearsal: what actually ran | — |

**Total SQL statements: 82.** Counting method: remove `--` line comments, block
comments, single-quoted literals and dollar-quoted bodies, then count each
top-level `;` once (so a `DO` block or a function body is one statement).
`BEGIN`/`COMMIT` and the two `SET LOCAL` lines are included.

Target-bound hashes (SHA-256 over the UTF-8 text with CRLF normalized to LF):

| Artifact | Bytes | SHA-256 |
| --- | --- | --- |
| `01_START_STOP_FOUNDATION.sql` | 78,466 | `55ae875ace5cea6ce97957373ce1ed4895297407854c0be4caee5aeeb67fb6bc` |
| `02_VERIFY_READONLY.sql` | 19,844 | `9b6902966c16c31631362c0fc14aabe5736f42e671569d91d21d5c1402bffd7d` |

Any edit invalidates these hashes and requires a fresh review. A hash match
proves byte identity only — not correctness for a target whose catalog has
drifted.

Reproduce (Node 22, from any directory):

```powershell
node -e "const fs=require('fs'),c=require('crypto');const h=t=>c.createHash('sha256').update(t.replaceAll('\r\n','\n'),'utf8').digest('hex');for(const f of ['01_START_STOP_FOUNDATION.sql','02_VERIFY_READONLY.sql']){const t=fs.readFileSync(f,'utf8');console.log(f,h(t),Buffer.byteLength(t.replaceAll('\r\n','\n')));}"
```

---

## 3. Target guard (exact text)

The first statement block refuses with:

```text
wrong_target: this foundation is bound to MAIN suopuhgtwyqkpupzvdng; got <value>.
Never run it against smarthatch-test zbwntspdecngnicllwlw or a local review database.
```

```text
start_stop_foundation_not_approved: set smarthatch.start_stop_foundation_approved = 'yes'
only after the owner go-ahead and the README prerequisites exist
```

Then there are **two apply paths**.

### 3.1 Default path — pre-Stage-C MAIN

If `public.incubation_ownership` and `incubator_sessions.owner_user_id` are both
absent, the file applies unchanged. Nothing else is required.

### 3.2 Post-Stage-C path — reviewed override (D-01, 2026-12-08)

If either object exists, the file refuses unless the operator explicitly sets:

```sql
select set_config('smarthatch.start_stop_foundation_post_stage_c','yes',false);
```

Without it, the refusal is the original text plus a hint naming that setting:

```text
catalog_looks_like_test_or_stage_c: public.incubation_ownership exists; this foundation
must apply to MAIN before Stage C, not to TEST and not after Stage C
HINT: If Stage C is confirmed applied to MAIN, set
smarthatch.start_stop_foundation_post_stage_c = 'yes' and re-run.
Do not set it to reach smarthatch-test.
```

```text
catalog_looks_like_test_or_stage_c: incubator_sessions.owner_user_id exists; wrong target for this draft
HINT: (same)
```

The override relaxes **only** the pre-Stage-C ordering rule. The target-ref check,
the approval check, the additivity rules and the service-role-only grant surface
are unchanged, and the override does **not** bypass the target ref (verified:
setting it while `smarthatch.target_ref` is the TEST ref still fails
`wrong_target`).

With the override set, the file must additionally prove this is MAIN and not TEST:

1. **Protected batch identity** from recorded evidence — exactly one
   `incubator_sessions` row with `id = 5`, and that row must be
   `status = 'Completed'`, `egg_type = 'Chicken'`, `egg_quantity = 6`,
   `eggs_hatched = 4`, `start_date::date = '2026-10-26'`,
   `end_date` (UTC date) `= '2026-11-18'`. Any mismatch stops with
   `protected_batch_identity_failed` and lists every differing field.
2. **No id 4** — any row with `id = 4` stops with
   `protected_batch_artefact_present`.
3. **Stage C in its expected minimal shape** — `incubation_ownership`,
   `incubation_memberships`, `incubator_sessions.owner_user_id`, the required
   columns, and a unique index on `incubation_ownership (session_id)`. A partial
   migration stops with `stage_c_shape_incomplete` and names the missing piece.

`end_date` is compared as a UTC date rather than with a bare `::date` so a
session-timezone offset cannot produce a false mismatch for the same recorded
instant.

MAIN before Stage C had neither object (2026-12-07 snapshot: 8 public tables, no
`incubation_ownership`, no `owner_user_id`). MAIN now has Stage C, and
`smarthatch-test` also has the SHARE-01 baseline — which is exactly why the
override path checks the batch-5 facts instead of trusting the presence of the
tables.

---

## 4. Object inventory (all new)

### Tables

`public.device_commands` — one row per requested hardware action.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid PK | `gen_random_uuid()` |
| `session_id` | bigint NOT NULL → `incubator_sessions(id)` | the batch |
| `device_id` | uuid NOT NULL → `trusted_devices(id)` | physical device |
| `command_type` | text CHECK `start\|stop\|settings` | |
| `requested_by` | uuid NULL | NULL under service-role-only access (D-08) |
| `idempotency_key` | text, 8–128 chars | |
| `payload` | jsonb NOT NULL | exact settings snapshot (start) / `{reason}` (stop) |
| `state` | text CHECK, default `pending` | six states, transition trigger |
| `created_at`, `updated_at`, `dispatched_at`, `confirmed_at`, `failed_at`, `timed_out_at` | timestamptz | |
| `attempts` | integer ≥ 0 | incremented on claim |
| `last_error` | text | |

`public.batch_stop_state` — **1:1 with the batch**; the physical stop outcome.

`public.batch_events` — append-only audit (`event_type`, `actor`, `from_state`,
`to_state`, `payload`, `created_at`; update/delete refused by trigger).

### Indexes carrying invariants

- `device_commands_idempotency_uidx` — UNIQUE `(session_id, command_type, idempotency_key)`.
- `device_commands_one_start_uidx` — UNIQUE `(session_id) WHERE command_type = 'start'`
  (race-proof backstop for "one Start per batch").
- `device_commands_session_idx` `(session_id, created_at desc)` and
  `device_commands_device_state_idx` `(device_id, state)`.
- `batch_stop_state_status_idx` on unresolved states only.
- `batch_events_session_idx`, `batch_events_command_idx`.

### Constraints

- `device_commands_state_check` — the six states.
- `device_commands_type_check`, `device_commands_idempotency_key_check`,
  `device_commands_attempts_check`.
- `device_commands_terminal_shape_check` — a terminal state must carry exactly
  one matching timestamp; pending/sent must carry none.
- `batch_stop_state_status_check` — the five stop statuses.
- `batch_stop_state_device_state_check` — confirmation evidence can only be
  `stopped` or `idle`.
- `batch_stop_state_shape_check` — `confirmed` requires `confirmed_at` +
  `stopped|idle`; `failed` requires `failed_at`; `sent` requires `sent_at`.

### Triggers

- `device_commands_enforce_transition_trg` — insert must be `pending`; identity
  and payload immutable; explicit transition map; terminal rows frozen.
- `batch_stop_state_enforce_transition_trg` — `confirmed` terminal; forward-only
  otherwise; failed → pending only as an explicit retry.
- `batch_events_reject_mutation_trg` — append-only audit.

### Functions

| Function | Signature | Role |
| --- | --- | --- |
| `incubation_request_start` | `(bigint, jsonb, text, uuid)` | record a Start command for an existing batch |
| `incubation_request_stop` | `(bigint, text, text)` | record an explicitly confirmed Stop |
| `incubation_record_stop_result` | `(bigint, uuid, text, text, text)` | the only writer of a confirmed Stop |
| `incubation_claim_commands` | `(uuid, integer)` | dispatcher claim (`pending → sent`) |
| `incubation_mark_command_timed_out` | `(uuid, text)` | explicit timeout; never automatic |
| `incubation_read_batch_status` | `(bigint)` | read helper, two separate results |
| `incubation_start_stop_block_reason` | `(bigint, uuid)` | the new-batch block predicate |
| `incubation_resolve_batch_device` | `(bigint)` | device resolution without invention |
| `incubation_start_stop_write_event` | `(bigint, uuid, text, text, text, jsonb)` | internal audit writer |
| `device_commands_enforce_transition` | `()` | trigger |
| `batch_stop_state_enforce_transition` | `()` | trigger |
| `batch_events_reject_mutation` | `()` | trigger |

All nine `incubation_*` functions are `SECURITY DEFINER` with
`set search_path = public, pg_temp`; the eight callable ones are
`service_role`-only. The internal audit writer and the three trigger functions
are executable by no client role at all. **No table ACL is granted to `anon`,
`authenticated` or `service_role`; RLS is enabled with zero policies.**

---

## 5. Why `batch_stop_state` is a 1:1 table and not a column

Three reasons, in order of weight:

1. **The owner made this change strictly additive.** `ALTER TABLE
   public.incubator_sessions ADD COLUMN ...` changes an existing object and
   would have to be reviewed with Stage C. A new 1:1 table does not.
2. **The stop outcome must never be conflated with batch status.**
   `incubator_sessions.status` is `Active | Completed` (record/lifecycle).
   `batch_stop_state.stop_status` is `not_required | pending | sent | confirmed |
   failed` (physical truth). Different tables make a `status = 'Stopped'`-style
   conflation structurally impossible; the read helper returns them as separate
   fields.
3. **A missing row is meaningful.** No row = no Stop was ever requested. That is
   reported as `not_required`, which is the correct answer for a batch completed
   before this foundation existed, without writing anything to that batch.

---

## 6. State machines

### 6.1 `device_commands.state`

| State | Exact meaning | Evidence | Set by | Terminal |
| --- | --- | --- | --- | --- |
| `pending` | Request recorded. Nothing has been claimed or sent. | transaction commit | `incubation_request_start` / `_stop` | no |
| `sent` | A dispatcher claimed it. A frame **may** have left; nothing is proven. | claim row | `incubation_claim_commands` | no |
| `timed_out` | No reply within an agreed window. **Outcome unknown.** | explicit call | `incubation_mark_command_timed_out` | no |
| `confirmed` | The device reported the end state (for Stop: `stopped`/`idle`). | attributable device report | `incubation_record_stop_result` | **yes** |
| `rejected` | The device explicitly refused; nothing was applied. | device error report | `incubation_record_stop_result` | **yes** |
| `failed` | Proven not applied, or a stop outcome that is not confirmed. | dispatcher/report | `incubation_record_stop_result` (a `timed_out` stop also lands here) | **yes** |

Allowed transitions (anything else raises `invalid_command_transition`):

```text
pending  → sent | confirmed | failed | timed_out | rejected
sent     → confirmed | failed | timed_out | rejected
timed_out→ confirmed | failed
confirmed, failed, rejected → (frozen)
```

### 6.2 `batch_stop_state.stop_status`

| Status | Meaning |
| --- | --- |
| `not_required` | No Stop has been requested for this batch (or the batch predates the foundation). |
| `pending` | A Stop request exists, not yet claimed. |
| `sent` | A dispatcher claimed the Stop; transport outcome not yet known. |
| `confirmed` | **The physical device reported it stopped.** The only state that proves outcome (2). |
| `failed` | Stop not confirmed and no longer progressing (rejected, transport failure, or timeout). Blocks a new batch until resolved. |

Command → stop state mapping: `pending→pending`, `sent→sent`,
`confirmed→confirmed`, `failed|rejected|timed_out→failed`.

Transitions: `not_required→pending|failed`; `pending→sent|failed|confirmed`;
`sent→confirmed|failed`; `failed→pending` (explicit retry with a new key) or
`failed→confirmed` (late attributable report); `confirmed` is terminal.

### 6.3 The rule in one line

> A saved batch, a sent command or an ACK **never** means the device stopped.
> Only `stop_status = 'confirmed'`, written by `incubation_record_stop_result`
> from an attributable device report, does.

This is enforced by constraint + trigger, not by wording: `confirmed` requires
`confirmed_at` and `device_state ∈ {stopped, idle}`, and no other function or
trigger writes `confirmed`.

---

## 7. Device identity and today's 0-row reality

Physical identity is reused, not invented:

- `device_commands.device_id` → `public.trusted_devices(id)` (uuid; the external
  `device_id` text stays the wire name).
- A Start also requires a **non-revoked** `public.device_batch_links` row for
  that `(device_id, session_id)`.

`trusted_devices` and `device_batch_links` both hold **0 rows on MAIN today**
(verified 2026-12-07). Therefore, by design:

| Call | Result today |
| --- | --- |
| `incubation_request_start(...)` | refused: `device_not_registered` |
| `incubation_request_start(...)` with a hand-made uuid | refused: `device_not_registered` |
| `incubation_request_start(...)` after registering a device but without a link | refused: `device_not_linked` |
| `incubation_request_stop(...)` | refused: `device_identity_unknown` |
| `incubation_claim_commands(...)` | refused: `device_not_registered` |
| `incubation_read_batch_status(5)` | works read-only: record saved, stop `not_required` |

No Start or Stop command can be recorded until a device exists **and** is linked
to the batch. That is fail-closed and is the intended state before the listener
and acknowledgement path exist.

---

## 8. Backend enforcement (not UI-only)

`incubation_request_start` refuses, in this order, with a stable reason code:

| Code | Condition |
| --- | --- |
| `batch_not_found` | no `incubator_sessions` row |
| `batch_not_active` | status ≠ `Active` (protects completed batches, incl. batch 5) |
| `device_identity_required` | null device |
| `device_not_registered` | no `trusted_devices` row |
| `device_disabled` | `enabled` is not true |
| `device_not_linked` | no non-revoked `device_batch_links` row for this batch |
| `incubator_command_in_flight` | any command for this device is `pending`/`sent` |
| `batch_already_stopped` | this batch's stop is `confirmed` |
| `batch_stop_in_flight` | this batch's stop is `pending`/`sent` |
| `batch_stop_failed_unconfirmed` | this batch's stop is `failed` |
| `previous_batch_stop_unresolved` | any other batch's stop is `pending`/`sent`/`failed` |
| `start_already_recorded` | this batch already has a Start command |

Additional refusals inside the RPC: `invalid_idempotency_key`,
`invalid_settings_snapshot`, `invalid_species`, `settings_session_mismatch`,
`idempotency_conflict`.

Idempotency: the same `(session_id, 'start'|'stop', key)` returns the existing
command with `replayed: true`; the same key with a different payload raises
`idempotency_conflict`. A lost response never creates a second command or batch.

Timeout: there is **no scheduler**. `incubation_mark_command_timed_out` is an
explicit call. After a timeout there is **no automatic retry**; a retry is a new
command with a new key, and it is not implemented automatically.

---

## 9. Exact sequence for the controlled MAIN run

> This is the sequence for the authorized run. It is **database-only**: no
> listener, no dispatch, no device, no app. The whole file is one transaction and
> self-verifies before `COMMIT`, so a failure cannot leave a half-installed
> foundation.

### 9.0 Which path applies now

Stage C has already been applied to MAIN (2026-12-08, owner-run). So the
**post-Stage-C path** is the current one: the override line is required, and the
file will prove the batch-5 identity before writing anything. The default
pre-Stage-C path is documented for a future clean environment only; do not try to
"get back" to it.

**Prerequisites (all must exist before step 1):**

1. Owner's written go-ahead naming this bundle's hashes (section 2) and the exact
   target `suopuhgtwyqkpupzvdng`.
2. A fresh logical backup of MAIN taken immediately before the change (schema,
   data, `supabase_migrations`, roles). The repository rule requires a verified
   restore path (Stage B); this change is additive-only, so the owner must
   explicitly accept or require that gate — do not infer it.
3. Confirmation that the SQL editor session is the MAIN project (check the
   dashboard project name against the ref).
4. Ally informed that no device will be contacted and no command will be sent.

**Steps (post-Stage-C path):**

1. In the MAIN SQL editor, set **all three** gate values and run the whole file
   including its `begin;` / `commit;`:
   ```sql
   set smarthatch.target_ref = 'suopuhgtwyqkpupzvdng';
   set smarthatch.start_stop_foundation_approved = 'yes';
   set smarthatch.start_stop_foundation_post_stage_c = 'yes';
   ```
   (or paste `RUN_1_START_STOP.sql`, which already contains the three
   `set_config` lines — section 14.)
   Expected: success, no rows. A gate or postcondition failure aborts the entire
   transaction — nothing is left applied. Do not "fix forward" inside the same
   session; stop and report.
2. Run `02_VERIFY_READONLY.sql` unchanged. Expected: `checks_failed = 0`,
   verdict `GO - foundation present and closed to client roles`. Verification is
   scoped by an in-body marker, so the extra Stage C functions do not pollute it.
3. Record evidence (screenshot or copy): the `02` output, `\df`-style function
   list, index list, and the two hashes from section 2.
4. Read-only sanity calls (these write nothing):
   ```sql
   select public.incubation_read_batch_status(5);          -- record saved, stop not_required
   select public.incubation_start_stop_block_reason(5, null); -- batch_not_active
   ```
5. Re-read batch 5 and confirm it is byte-identical to the pre-change values
   (`Chicken`, 6 eggs, 4 hatched, start `2026-10-26`, end `2026-11-18`,
   `Completed`) and still owned by Kath's account. Any difference is a NO-GO.
6. Confirm `select count(*) from public.trusted_devices` and
   `... device_batch_links` are still `0`. If they are not, stop: this draft
   assumed an empty device set.
7. Only then record the completion in the project decision register (source,
   date, scope, target ref, hashes, `02` result).

**Steps (default pre-Stage-C path, not current):** identical, minus the third
`set` line. The file proves the absence of the Stage C objects instead of the
batch identity.

**Stop conditions:** any nonzero `checks_failed`; any batch-5 difference; any
non-empty device table; any error opening the transaction; any drift between the
recorded catalog and `02`.

**Not part of this run:** creating a batch, registering a device, linking a
device, sending a command, enabling Start in the app, or any hardware action.

---

## 10. Additivity — what "no existing object is altered" means here

`01` creates only new names. Mechanically:

- three `create table if not exists` (names absent on MAIN today);
- indexes/constraints/triggers on those new tables only;
- `create or replace function` for names that the guard has already proven are
  either absent or carry the `STARTSTOP-FOUNDATION` marker in `pg_proc.prosrc`;
- `revoke`/`grant` only on the new functions, the new tables and their sequence.

There is **no** `ALTER TABLE`, `DROP`, `CREATE OR REPLACE POLICY`, `ALTER
DEFAULT PRIVILEGES`, `GRANT` to a client role, or `UPDATE/DELETE/INSERT` against
any pre-existing table. `incubator_sessions`, `active_settings`,
`trusted_devices`, `device_batch_links`, `incubation_sensor_readings`,
`ingest_nonces`, `sensor_readings` and `incubator_presets` are only **read** by
the new functions.

The rehearsal proves this by diffing a full catalog fingerprint (relations,
columns, constraints, indexes, policies, table/column grants, routines, triggers)
before and after, and by comparing batch 5 and every row count. See
`REHEARSAL.md`.

---

## 11. Every `-- DECISION REQUIRED` marker

Re-list with:
`Select-String -Path *.sql -Pattern 'DECISION REQUIRED'`.

| ID | Decision | Owner | Draft's safe default |
| --- | --- | --- | --- |
| D-01 | **RESOLVED 2026-12-08.** Relax the MAIN-shape assertion so `01` can be applied after Stage C? | Kath (directive) | Implemented as the reviewed override `smarthatch.start_stop_foundation_post_stage_c = 'yes'`, which additionally proves MAIN via the batch-5 identity and requires the Stage C shape. It does not bypass the target ref. |
| D-02 | Is "previous batch stop unresolved" global or per physical incubator? | Kath + Ally | **Global** (one unit; D1 unresolved) |
| D-03 | Must Start require a pre-existing non-revoked `device_batch_links` row, or should Start create it? | Kath + Ally | Require it; no implicit write |
| D-04 | Command lease expiry / re-dispatch after a claim (same `command_id`) | Kath + Ally | No lease; claim stays until explicit result/timeout |
| D-05 | Timeout values (T_dispatch, T_reply, T_state) and who may declare a timeout | Ally + Kath | No value hard-coded; explicit call only |
| D-06 | Stop retry limit / cooldown after `failed`/`rejected`/`timed_out` | Kath + Ally | Allowed manually with a new key; no auto retry |
| D-07 | Must batches completed **before** this foundation (e.g. batch 5) carry an explicit `not_required` row before a new batch starts? | Kath | **No** — absence means `not_required`; the batch cannot restart (status check) and does not block (no unresolved stop, no device). Conservative alternative requires writing to a protected completed batch, which is not done |
| D-08 | Operator attribution for service-role calls (`requested_by`/`actor` are NULL today) | Kath | Leave NULL and record the gap; do not invent an operator identity |
| D-09 | Approved temperature/humidity/turning envelope; may the backend range-check? | Ally + qualified review | Presence/type/batch-consistency only; firmware must fail closed |
| D-10 | May a late attributable report confirm a stop that was already `failed`/`timed_out`? | Kath + Ally | Yes (`failed→confirmed`, `timed_out→confirmed`), with no age bound yet |
| D-11 | Is Stop allowed while the Start outcome is unknown? | Ally + Kath | **Yes** — refusing would leave an unconfirmed-running unit unstoppable |
| D-12 | Is a `settings` command type in scope at all? | Kath | Type allowed by CHECK; no RPC creates one |
| D-13 | Species casing on the wire; may a non-Chicken species physically Start? | Kath | Case-insensitive match to the batch row; no Chicken-only rule added |
| D-14 | May the read helper be granted to the app later? | Kath | No; service-role only until Stage C authorization is decided |
| D-15 | Which reviewed path writes `Completed` + `eggs_hatched`? | Kath | Not this file; keep it independent of stop confirmation |

No thresholds, freshness windows, timeouts, ranges, retry counts or approvals
have been invented. Lock/statement timeouts reuse the reviewed `5s`/`60s`
convention from `v2-group-testing`.

---

## 12. What this does NOT do

- **No hardware control.** No dispatcher, transport, polling, MQTT, WebSocket or
  retry loop. `incubation_claim_commands` only marks rows; it sends nothing.
- **No app exposure.** No table grants, no RLS policies, no PostgREST-visible
  path, no UI change. Start/Stop stay unavailable in the app.
- **No production apply performed.** This is a local draft.
- **No batch creation, ownership, settings write, or completion.** It cannot
  save a batch `Completed` or store a hatch count; that is the existing
  completion/result path (D-15).
- **No automatic Stop at expected duration** and no automatic completion.
- **No writes to batch 5, no id 4, no backfill, no row correction.**
- **No device or incubator table.** It reuses `trusted_devices` /
  `device_batch_links`; Cha's physical `incubator_id` model (plan D1) is still
  open.
- **No per-device credential work**, no firmware, no wiring, no powered test.
- **No Stage C ownership/shared-access/RLS reconciliation.** This file does not
  modify Stage C objects; on the post-Stage-C path it only reads them to prove
  the target and the migration shape.
- **No ACK semantics.** Nothing here reads an ACK as "running" or "stopped"; the
  only accepted stop evidence is an attributable report passed to
  `incubation_record_stop_result`.

---

## 13. Local verification status

| Check | Result |
| --- | --- |
| Statement count + SHA-256 (Node 22) | Ran; numbers in section 2 |
| PGlite apply rehearsal — **Path A** pre-Stage-C MAIN | **RAN** — 70/70 checks |
| PGlite apply rehearsal — **Path B** post-Stage-C MAIN (override required) | **RAN** — 71/71 checks, including refusal without the override and `02` GO |
| PGlite apply rehearsal — **Path C** TEST-like / half-migrated catalogs | **RAN** — 8/8 refusal checks |
| PGlite apply rehearsal — **Path D** generated owner files | **RAN** — 5/5 checks |
| Hosted MAIN read-only catalog check of this draft's object assumptions | Not performed by this lane; relies on the coordinator's 2026-12-07 read-only snapshot |
| Real MAIN apply | **NOT RUN** |
| App / Android behaviour | **NOT RUN** (and not enabled) |
| Device, firmware, listener, physical Stop | **NOT RUN** (no listener exists yet) |

Totals and limits are in `REHEARSAL.md` (154/154 checks across A–D; PGlite is not
PostgreSQL 17.11 and is not MAIN).

---

## 14. Owner-facing apply files (generated, not hand-edited)

`C:\Users\ACER\Downloads\SmartHatch-DB-Apply\`

| File | Contents |
| --- | --- |
| `RUN_1_START_STOP.sql` | the reviewed `01` with the three `set_config` lines prepended |
| `RUN_1a_START_STOP_part1.sql` | lines 1–754 of `RUN_1` |
| `RUN_1b_START_STOP_part2.sql` | lines 755–1370 of `RUN_1` |

**Transformation applied (identical to the previous release, verified
byte-for-byte against it):**

1. Full-line comments removed: every line whose trimmed text starts with `--`.
2. Blank lines removed: every line whose trimmed text is empty.
3. Everything else kept verbatim (indentation, string literals, dollar-quoted
   bodies, `begin;`/`commit;`).
4. Three `select set_config(..., false);` lines prepended:
   `smarthatch.target_ref` = `suopuhgtwyqkpupzvdng`,
   `smarthatch.start_stop_foundation_approved` = `yes`,
   `smarthatch.start_stop_foundation_post_stage_c` = `yes`.
5. LF line endings, UTF-8 without BOM, no trailing newline.
6. Split at line **754** (55.0 % of 1,370 lines), on a line boundary. Part 1 ends
   with `declare`; part 2 starts with `  v_existing  public.device_commands%rowtype;`.
   **Part 1 alone is intentionally invalid.** Paste part 1 and part 2 into the
   same SQL editor buffer (or paste `RUN_1`) and run once.

**The stripped hashes differ from the pristine hashes** — comments and blank
lines are removed, so the bytes are not the reviewed file:

| Artifact | Bytes | SHA-256 |
| --- | --- | --- |
| `01` pristine (reviewed) | 78,466 | `55ae875ace5cea6ce97957373ce1ed4895297407854c0be4caee5aeeb67fb6bc` |
| `RUN_1_START_STOP.sql` (stripped) | 53,911 | `bd519280f8b9f889e372c42230114fa2e47e5f4bc9b9736ea321be6b6d77c07d` |
| `RUN_1a` part 1 | 31,110 | `a6e894d1c0a27a1518d5ff60fc1b0c908c18706179c6aeb09c355acd17497bf5` |
| `RUN_1b` part 2 | 22,800 | `61ee034717f0f243e71a515ae374def14f8a5442e4d3e5506facf5cd6512ecf5` |

A stripped-hash match proves the file is the reviewed draft minus comments; it
does not prove the draft is correct for the target. The generated `RUN_1` was
also executed by the rehearsal harness on both catalog shapes (Path D).

Regenerate with `gen-run-files.mjs` in the rehearsal scratch directory; it
re-derives the same bytes and prints these numbers.
