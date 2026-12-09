# Follow-up review for Cha and Ally — 6 December 2026

Source review only. No attached code executed, database connection, deployment,
firmware connection or powered test. Reported test counts are not reruns here.

## Cha: improvements acknowledged

The revised migration removes the invalid partial UNIQUE / CREATE POLICY IF NOT
EXISTS syntax, explicitly revokes PUBLIC/sequence access, narrows device metadata
SELECT grants, and adds finite-value/status consistency checks.
The query test now checks `session_id=eq.1`. The function documents remaining
limitations, preserves sample identity across retries and removes the proposed
24-hour sample-age rejection.

These are useful corrections, but are not deployment acceptance.

## Upload function: new blocking defect

In attached `index.ts`:

- Line 423 declares `const sampleId = body.sample_id`.
- Line 594 uses bare `sample_id` in the reading insert object.
- Line 671 uses bare `sample_id` in the new-reading response.

There is no variable named `sample_id`. Use `sample_id: sampleId` in both places.
The insert-object ReferenceError currently occurs after nonce consumption and is
caught as COMMIT_UNKNOWN. A fresh reading cannot reach the intended insert path.
Fixing only line 594 would still leave the success-response failure at line 671.

Node syntax parsing is not TypeScript type checking, Deno execution or an upload
test. Add a real function test for a successful first upload and response, then
duplicate/conflict/replay and failure cases. The four attached query tests check
request construction/empty results, not actual wrong-account RLS or rejected
wrong-batch responses. The other reported tests were not attached.

## Remaining pre-deployment blockers

1. **Per-device identity:** the function uses one global HARDWARE_INGEST_KEY and
   also sends that raw secret as X-Hardware-Key. Anyone possessing it can sign
   as any registered device. hardware_key_hash is unused. Agree/review per-device
   provisioning, verification, disabling and rotation, with secrets kept private.
2. **One safe save operation:** enabled/link checks, nonce consumption and sample
   persistence are separate calls. A link/device can be revoked between checks
   and save. Implement a reviewed server-only transaction with appropriate locking
   and tests; do not merely relabel the existing flow as atomic.
3. **Correct current reading:** received_at ordering alone allows an old sample
   uploaded late to replace a newer measurement on screen. Agree selection,
   tie/restart/clock rules and show unknown freshness honestly.
4. **Runtime testing:** execute SQL against the agreed base and test permissions,
   constraints and concurrent requests. Grammar parsing does not prove RLS works.
   New code must be tested with the consolidated source before integration.

Additional points to reconcile:

- The migration still says nonce storage enables exactly-once delivery at lines
  127–128. Remove that claim; the function correctly documents weaker guarantees.
- The migration's table-level revokes do not remove independent old column grants
  if tables already exist. Inspect/assert those privileges and refuse unexpected
  schemas/policies rather than assuming IF NOT EXISTS guarantees the right shape.
- The legacy sensor table is not altered by this file: “read-only archive” needs
  verified separate lockdown and appropriate legacy visibility rules.
- Agree source/value provenance for -20..60 C accepted input, +/-15 minute request
  time window, five-minute future-sample allowance, body/rate limits. These are
  proposed implementation limits, not approved species operating thresholds.
  Unknown acquisition time differs from a trusted current request clock; the
  ESP32 still needs a workable request-timestamp source.
- Enforce agreement between clock_status and measured_at. Missing and malformed
  status types should have deliberately different handling; do not silently
  normalize malformed channel states into an approved shape.
- Canonical sample comparisons and response IDs must preserve bigint precision:
  `String(stored.session_id)` cannot recover digits already rounded by JS parsing.
- The active-link uniqueness restricts a device/session pair, not one session per
  device. Resolve physical-unit authority, delayed uploads and relinking explicitly.
- Device policy evaluation and credential-column denial need real RLS tests,
  including revoked, anonymous/unverified and unrelated-account access.
- Preserve the newest consolidated owner/monitor/result routes. Do not substitute
  a full older SupabaseService or details screen.

The 30-second freshness and 24-hour maximum-age rules remain unselected.
No reading means no recent report, not a confirmed broken sensor.

## Ally: materials list received, corrected source still needed

The document `Samarthatch-used-materials-1 (2).docx` is useful for inventory but
does not demonstrate installed wiring, firmware features, electrical clearance
or actual test results.

Please send:

1. Exact corrected Uno and ESP32 sketches (private or credential-redacted copies).
2. Full build/link logs, exact board selections and pinned ESP32 core version.
3. Corrected control/fault behavior, safe alarm-reset/restart behavior and servo
   schedule status; distinguish implemented, proposed and tested.
4. Actual installed parts/wiring and power distribution reviewed by the responsible
   qualified person. No occupied-controller experiment is requested.

### Materials-list mismatches/questions

- It lists a **20x4 LCD**, while supplied original code configures **16x2**.
  Incubation-day display is claimed in the list but not implemented by that code.
- It lists a **W5100 Ethernet shield** as well as ESP32. Identify whether the shield
  is actually installed or historical. If installed, check SPI/chip-select use:
  it can overlap original D10/D12 relay assignments (and other shield pins).
  Selected telemetry route remains Uno/UART/ESP32/Wi-Fi, not a reopened choice.
- ESP32 description claims paired-app commands and time/device-status upload.
  Supplied original firmware implements neither that command path nor those
  uploaded fields. Label planned capabilities separately.
- Buzzer description claims bulb/humidifier failure detection and completion
  alarms. Those require evidence/feedback mechanisms and code; relay commands
  alone cannot confirm load operation.
- A **12 V, 2 A** adapter is nominally **24 W**. Each listed bulb is **25 W**.
  If even one such bulb is powered from that adapter at its rated voltage, its
  rated load already exceeds the adapter's output, before fans/other loads.
  Confirm actual ratings, separate supplies, conversion losses and startup loads
  with a qualified reviewer; do not infer safety or rewire from this list.
- MG996R power/transient load, separate regulated supply, grounding and mechanical
  limits need review. Do not power it from a logic pin or assume the listed buck
  converter's unspecified current rating is sufficient.
- Exact installed sensor/RTC/relay variants and independent overtemperature
  protection remain to be documented. Old relay rating labels are not proof of
  suitability for the actual load/wiring.

No new numeric species profile approval is requested: reconcile candidate
engineering constants against the exact previously approved profiles.

## Next sequence

Cha fixes the upload variable defect and adds executable function tests while
reconciling device identity/atomic storage with the consolidated branch.
Ally supplies corrected sources/build evidence and clarifies installed hardware.
Kath continues the account/shared-record UI in the consolidated session.
Then review one common payload, device/batch link and time/fault contract.
Any hosted rollout, credential changes or safe physical tests require their own
explicit scope and authorization.
