# Superseded migration candidates — do not apply

These files were originally written as timestamped migrations but were never part
of the applied migration chain. They are kept here, outside `supabase/migrations/`,
so a bare `supabase db push` cannot replay them.

| File | Why it is here |
|---|---|
| `20261130100700_incubator_sessions_update_guard.sql` | Superseded by `20261203000000_sec04_owner_completion_guard.sql` (SEC-04 completion guard). |
| `20261130120000_sec01_user_id_column.sql` | Superseded by the SEC-01 authorization hardening chain (`20261203000100_sec01_authorization_hardening.sql`). |

See `docs/SECURITY-IMPLEMENTATION-TRACKER.md` for the applied TEST chain. This
directory is a historical/offline reference only; it is **not** approval,
execution evidence, or permission to change a database.
