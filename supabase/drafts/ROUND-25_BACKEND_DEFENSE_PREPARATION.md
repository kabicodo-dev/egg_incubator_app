# ROUND-25 — SmartHatch Backend Defense Preparation
## Defense-ready explanation of the backend architecture and database decisions

Date: 2026-11-26 · Round: 25 · Type: documentation-only (no technical action)

---

## 1. Main defense explanation (spoken script)

"SmartHatch is an egg incubator prototype built around a single physical machine — one Arduino Uno that regulates temperature, humidity, and turning, controlled from an Android app. My focus is the backend: how the app's data is stored, shared, and kept consistent in the cloud.

For the backend I use **Supabase**, which is a managed PostgreSQL database with a built-in REST layer called **PostgREST**. PostgREST automatically turns every database table into a web API, so the Flutter app can read and write rows using ordinary HTTPS requests — no separate backend server to maintain. The Flutter app talks to Supabase through a single service class, `lib/services/supabase_service.dart`, which issues plain `select`, `insert`, and `update` calls against the tables.

The current prototype uses **anonymous authentication**: when the app opens, it signs in anonymously (`signInAnonymously()`), which gives each installation its own database identity but asks the farmer for no email or password. This was a deliberate prototype decision — we treat every installation as an equal peer of the same single machine, and we do not yet implement per-user accounts.

There are **four tables** in our production database. `incubator_presets` holds the species profiles (target temperature, humidity, days). `active_settings` holds the currently chosen setpoints for the running batch. `incubator_sessions` holds every batch — the history — with its start time, egg count, species, status, and hatch count. `sensor_readings` holds the latest temperature and humidity reading.

The most important rule is the **global single-active-session rule**: only one batch can be `Active` at a time, because there is only one physical incubator. We enforce this in three layers — a UI guard, a service-level pre-check before creating a session, and most importantly a **partial unique index** on the `incubator_sessions` table that makes a second `Active` row physically impossible at the database level.

When a farmer starts a batch, the app inserts a new `Active` row into `incubator_sessions`. When the batch finishes, the app updates that row to `Completed` with the hatch count. The Arduino itself never touches the cloud — it has no network stack; the Flutter app drives it over a USB serial connection with simple actuator commands.

I chose this simple **global model** rather than user ownership and membership because the current requirement is one machine and one batch. Ownership and membership are real features we have designed and even built into our TEST database, but they are not needed by the current app, so we have deliberately deferred them rather than ship unused complexity."

---

## 2. The four MAIN tables (simple explanations)

| Table | Role | What the app does | Practical example |
|---|---|---|---|
| `incubator_presets` | Species lookup — fixed profiles (temp/humidity/days) per species. | `getPresets()` reads all rows, ordered by `id` (`supabase_service.dart:56–62`). | "Chicken → 37.8°C, 55%, 21 days." |
| `active_settings` | The currently chosen setpoints for the running batch. | `updateActiveSettings()` reads the first row then updates it (or inserts if none) (`supabase_service.dart:66–96`). | "The farmer set Chicken, 37.8°C, 55%." |
| `incubator_sessions` | The batch/history log. | `createSession()` inserts an `Active` row; `completeSession()` sets it to `Completed` with the hatch count; `getSessions()`/`getActiveSession()` read it (`supabase_service.dart:125–245`). | "Batch #3, Chicken, 12 eggs, started 2026-11-20, 11 hatched." |
| `sensor_readings` | The latest temperature/humidity reading. | `getLatestReading()` reads only the newest row (`supabase_service.dart:287–296`); **the app never inserts here**. | "Currently 37.9°C, 54%." |

No foreign keys join these four tables in the current MAIN schema; each is a simple standalone table (verified Round-20: MAIN has 4 primary-key constraints and no foreign keys).

---

## 3. TEST versus MAIN explanation (panel answer)

**"Why does TEST have nine tables while MAIN has only four?"**

"MAIN is our production database for the current prototype, which needs only four tables. TEST is a development database where we built and tested a more advanced design: a **per-session ownership and membership model**. Those extra five tables — `incubation_memberships`, `incubation_ownership`, `incubation_results`, `incubation_access_audit`, and `incubation_notifications` — plus 23 helper functions and 9 triggers, implement features like inviting monitors, tracking which account owns each batch, approving hatch results, and per-owner sessions.

That advanced model is not broken or useless — it is genuinely more capable. But our current Flutter app does not use any of it: it still signs in anonymously and talks only to the four base tables. More importantly, the TEST model changes a core rule: it switches from **one globally active batch** to **one active batch per owner**. That would break the app's assumption that a single machine can have only one active batch at a time.

So we made a deliberate engineering decision: keep MAIN on the simple global model that matches the app, and **defer** the ownership/membership architecture until it is actually required. It is a documented, evidence-based choice, not an oversight."

---

## 4. Likely panel questions and suggested answers

1. **Why did you choose Supabase?** Supabase gives a managed PostgreSQL database with PostgREST auto-generating a REST API from the tables, plus built-in auth and Row Level Security. For a prototype this removes the need to write and host a custom backend server, while keeping real PostgreSQL underneath.

2. **What is anonymous authentication?** The app calls `signInAnonymously()`, which creates a database identity without a username/password. Each install becomes an "authenticated but anonymous" user — a peer of the one shared machine. *(Verified: `lib/main.dart:37`.)*

3. **Why don't you have user ownership?** The approved design (`BE-01` D1/D2) treats the *physical incubator* as the single owner conceptually. The current requirement is one machine/one batch, so per-user ownership is deferred future scope, not yet needed by the app.

4. **How do you prevent two active batches?** Three layers: (a) a UI guard, (b) a service pre-check (`getActiveSession()` before insert), and (c) a **partial unique index** on `incubator_sessions` that permits only one `status='Active'` row. The database index is the authoritative guard; a losing insert returns error `23505`, which the app maps to a friendly message.

5. **What happens when a session is completed?** `completeSession()` updates the row to `status='Completed'`, sets `end_date`, and stores `eggs_hatched` — a single atomic UPDATE. The row stays in history.

6. **Why is `sensor_readings` read-only from the app?** In the current code the app only *reads* the latest reading (`getLatestReading()`); there is no app-side insert. The actual producer of those rows is unverified — I do not claim the app writes them.

7. **Why are there only four tables in MAIN?** Because four tables cover everything the current app does: species presets, current settings, batch history, and the latest reading. Nothing more is needed for the single-machine prototype.

8. **Why does TEST have additional tables?** TEST holds a more advanced per-session ownership/membership design (five extra tables, 23 functions, 9 triggers) that we built and evaluated but are not using yet.

9. **Why didn't you migrate all TEST tables into MAIN?** Because the app does not use them and they would change the single-active rule from global to per-owner, breaking the current app's assumptions. It is safer to keep MAIN matched to the app.

10. **Is your database production-ready?** No. The schema is verified, but production readiness requires backup/restore validation, a migration rehearsal, and an independent security review — none of which has been performed. I would not claim production-ready from schema comparison alone.

11. **How are sensor readings connected to incubation sessions?** In the current schema they are **not** connected — `sensor_readings` has no `session_id` column. That is a known gap for future work; the app reads only the single latest global reading.

12. **What happens if the internet connection is lost?** Honestly, the current app has no offline queue or local persistence for cloud operations — it requires connectivity for its cloud writes. Offline synchronization is a future improvement, not implemented.

13. **Does the Arduino communicate directly with Supabase?** No. The Arduino has no network stack. The Flutter app drives it over USB serial with individual actuator commands; only the app talks to Supabase.

14. **Can the system support multiple incubators?** Not currently. The design assumes one physical machine with one global active batch. Multi-incubator support is deferred future scope.

15. **What would you improve in the backend in the future?** Add user ownership/membership with verified email, link sensor readings to sessions, add offline synchronization, and complete backup/restore and a security review before any real deployment.

*(For 6, 11, 12 the answers are deliberately honest — they distinguish verified current behavior from future work rather than guessing.)*

---

## 5. Technical accuracy checklist — statements to AVOID

- ❌ "The app supports multi-user ownership or membership." *(It uses anonymous auth; ownership/membership is not implemented.)*
- ❌ "The Arduino connects directly to Supabase." *(It has no network stack; only the app talks to Supabase.)*
- ❌ "Sensor readings are linked to sessions." *(`sensor_readings` has no `session_id`.)*
- ❌ "All nine TEST tables are used by the application." *(The app uses only the four legacy tables.)*
- ❌ "The database is production-ready." *(No backup/restore/security/migration validation has been performed.)*
- ❌ "The app supports offline sync or realtime updates." *(No offline queue; no realtime subscription.)*
- ❌ "Ownership/membership is formally approved." *(Only `BE-01` D1/D2 global decisions are recorded; ownership is deferred and the migration disposition is still `RECOMMENDED — AWAITING USER REVIEW`.)*
- ❌ "The migration package was executed." *(It is paused and has never run.)*

---

## 6. Short versions for defense

### 30 seconds
"SmartHatch is a single-machine egg incubator. The backend is Supabase — a managed PostgreSQL with an auto-generated REST API. A Flutter app signs in anonymously and uses four tables: presets, settings, sessions, and sensor readings. The key rule is one active batch at a time, enforced by a database unique index. The Arduino is driven locally over USB and never touches the cloud."

### 1 minute
"SmartHatch's backend is Supabase, a managed PostgreSQL database with PostgREST, which turns our four tables into a REST API the Flutter app calls directly — no custom server. The app signs in anonymously, treating every installation as a peer of the one machine. Four tables cover everything: `incubator_presets` for species profiles, `active_settings` for current setpoints, `incubator_sessions` for batch history, and `sensor_readings` for the latest reading. The core invariant is the global single-active rule: a partial unique index on `incubator_sessions` makes a second active batch impossible. The Arduino regulates the incubator locally over USB and has no network access. We deliberately keep the simple global model rather than user accounts, because one machine and one batch is all the current prototype requires; a more advanced ownership/membership design exists in our TEST database but is deferred."

### 2 minutes
Add to the 1-minute version: "Let me explain the four tables more concretely. `incubator_presets` holds fixed species profiles — for example Chicken at 37.8°C and 55% humidity for 21 days. `active_settings` holds the setpoints the farmer actually chose for the current run. `incubator_sessions` is the lifecycle log: starting a batch inserts an `Active` row, and finishing it updates that row to `Completed` with the hatch count. `sensor_readings` stores the latest temperature and humidity, which the app reads but does not write. The single-active rule is enforced three ways: a UI guard, a service pre-check, and — decisively — a partial unique index in PostgreSQL. Now, why does TEST have nine tables while MAIN has four? Because in TEST we prototyped a richer per-session ownership model — memberships, ownership, results, audit, notifications — but that model switches the rule from one global active batch to one active batch per owner, which the current app does not support. So we kept MAIN aligned to the app and deferred the advanced design. The system is honest about its limits: no offline sync, no sensor-to-session linkage, and no production-readiness claim until backup, restore, and security are validated."

---

## 7. Presenter learning guide (simple terms)

- **Backend** — the server/cloud side that stores data and enforces rules (here: Supabase).
- **Database** — organized storage of records (here: PostgreSQL, with tables).
- **Supabase** — a managed platform providing PostgreSQL + a REST API + auth + security rules in one service.
- **PostgREST** — the tool that automatically exposes each database table as a web endpoint, so the app can read/write rows over HTTPS.
- **Anonymous authentication** — a login that needs no username/password; each install gets an identity (`signInAnonymously()` in SmartHatch).
- **Row Level Security (RLS)** — database rules that decide, per table, which rows a user may read or change. (SmartHatch's legacy policies are currently permissive — `USING (true)`.)
- **Primary key** — a column that uniquely identifies each row (e.g. `incubator_sessions.id`).
- **Foreign key** — a column that references another table's primary key. (MAIN has none; TEST's `incubation_*` tables use them to link to `incubator_sessions`/`auth.users`.)
- **Partial unique index** — a uniqueness rule that applies only to some rows. SmartHatch's `incubator_sessions_single_active` makes `status='Active'` unique, so history rows can repeat but only one batch can be active.
- **Global single-active-session rule** — "at most one active batch in the whole system," matching one physical incubator.
- **API** — the interface an app uses to talk to a service (SmartHatch uses Supabase's auto-generated REST API).
- **Data synchronization** — keeping a device's data and the cloud in agreement. *(SmartHatch currently has none — offline sync is future work, so the term is explained but not claimed as implemented.)*

---

## Operation-boundary confirmation (all avoided)

- Supabase access / SQL / DB inspection: **NO**
- Docker / CLI / PostgreSQL / service startup: **NO**
- Migration / backup / restore / fixtures: **NO**
- Credential / `.env` / `.temp` inspection: **NO**
- Source / firmware / config / test / tooling modification: **NO**
- Git operations: **NO**
- ZIP creation/modification: **NO**
- File modifications: only this report.

**STOP** — this round produced defense-preparation documentation only; no technical action was performed or authorized.
