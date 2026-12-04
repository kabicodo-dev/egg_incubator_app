# One SmartHatch account across website and Android

Authority: Kath's explicit clarification and implementation approval on
2026-12-03, recorded as D41 and D42 in the
[decision register](../instructions/DECISIONS.md).

## User-facing target

1. Create a real email/password account from the website or Android app.
2. Complete the required email verification; sign in normally on either client.
3. Both clients identify the same Supabase user in the same main project.
4. Both show only that account's owned or explicitly shared records, results,
   invitations and notifications.
5. A separate **Admin sign in** form uses the same ordinary credentials.
   Server-verified ownership grants tools for that account's **own incubations**,
   not all farmers. There is no second account store or public administrator setup.

Independent sessions on different devices are normal; one account does not mean
copying tokens between clients. Ordinary local logout does not silently revoke
other devices. Authentication is not record ownership or administration.

## Architecture boundary

```text
Website account form ─┐
                     ├─ Main Supabase Auth: one account identity
Android account form ┘             │
                                   ├─ Scoped workspace/read API
                                   ├─ RLS and verified owner/monitor checks
                                   └─ Audited, authorized mutation RPCs
```

Main target: `https://suopuhgtwyqkpupzvdng.supabase.co`. Public configuration is
not a credential for privileged access; no service-role secret belongs in either
client. Missing configuration or unavailable authorization fails closed.

The historical browser-local simulator is a testing artifact only. Its accounts,
administrator exercises, virtual history and owner-reported snapshot are not
genuine cloud records. Preserve them separately without upload/conversion and
remove their choices from the normal main-page journey.

## Parallel lane ownership

| Lane | Deliverable | Does not decide or execute |
| --- | --- | --- |
| Backend | Shared verified/scoped workspace and session-read contract; SQL draft and negative assertions | Hosted migrations, legacy assignment, global administrator scope, source ingestion |
| Website | One real account entry and server-backed workspace UI; separate test artifact, no local-account fallback | Privileged setup, cloud activation or callback destinations |
| Android | Same-account/client workspace integration, lossless ID parsing, private navigation and account-switch isolation | New hardware/Start semantics or client-granted roles |
| Acceptance review | Cross-platform evidence matrix and narrow unresolved decisions | Approval votes, deployments or account provisioning |
| Coordinator | Contract reconciliation, integration, regression/security review and decision records | Silent resolution of product choices |

New read APIs are local candidates until the backend lane supplies their exact
response contract and both frontend lanes agree on parsing. Neither client may
invent an endpoint, assume a deployed function, or fall back to global tables.
JavaScript-facing bigint IDs must be canonical decimal strings, not lossy Number
casts. Actual readings require authoritative source/session mappings; absent
telemetry stays unavailable.

## Verification levels

- **Local client tests:** fake SDK/API behavior, scoped parsing, account changes,
  stale-response rejection, logout and no simulator/storage fallback.
- **Local PostgreSQL:** real grants/RLS/transaction behavior against synthetic
  identities. The available PostgreSQL 17.5 WASM runner is sequential; it does not
  establish independent-connection concurrency or cryptographic Auth verification.
- **Hosted end-to-end, later authorized:** website-created verified account signs
  into Android and vice versa; both see matching authorized record IDs and saved
  outcomes. Wrong account, revoked monitor and expired session are denied.
- **Native/device/hardware:** separate evidence; no widget or SQL test substitutes
  for it. No hardware commands are required to prove account/record access.

The previous integration's 642 Flutter, 60 website and 110 existing Node boundary
passes are the starting baseline, not verification of this next implementation.

## Gates retained

- Email-return/callback/recovery destination remains deferred.
- Hosted email/Auth settings and redirect configuration are not approved.
- Own-incubation scope is settled by D42. No global application administrator
  registry/provisioning is needed for that scope; ownership assignment remains
  a separately reviewed hosted operation.
- No guessed assignment of legacy session 4 or automatic local-record migration.
- No hosted backup/cutover, account deletion, merge or deployment without an exact
  reviewed plan and separate execution approval.
- Native PostgreSQL concurrency remains blocked by the failed portable download;
  do not relabel sequential WASM results as race tests.

Local coding can advance independently of these gates, but end-to-end completion
must remain explicitly unverified until its actual acceptance tests are run.

## Local integration progress (2026-12-03)

- Backend exact read contract and server-derived own-management capability are
  integrated locally. Sequential PostgreSQL/WASM assertions pass, not concurrency
  or hosted Supabase verification.
- Website uses an exact read decoder and same-client scoped mutation port, with
  persisted readback and uncertain-outcome handling. Admin entry is visible;
  simulator choices are absent from the main journey. Configuration remains null
  and CSP denies live connections.
- Android has the separate same-account Admin form, guarded workspace reader,
  owned-record list and ownership-rechecked route to existing shared-access tools.
  Oversized IDs remain exact but cannot enter legacy integer management screens.
- This is **partial**, not the completed cross-platform backlog. Android ordinary
  record/detail views still need full exact-contract integration. Owner result
  review and durable access-history UI need further integration review; the new
  administration list does not complete those requirements.
- Hosted same-UUID/same-record acceptance, email return/recovery, native behavior,
  migration/cutover and hardware remain unverified or gated as above.
