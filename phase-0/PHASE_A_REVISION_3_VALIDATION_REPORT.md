# RelayNest — Phase A Revision 3 Validation Report

> **Revision 4 Supersedence Note (2026-12-11):** D1 budget verification (Metrics A/B/C separation and batching fix) and reproducible local SQLite prototype execution (`PHASE_A_SQLITE_PROTOTYPE_TEST.sql`, `PHASE_A_SQLITE_PROTOTYPE_TEST_REPORT.md`) are superseded by [`PHASE_A_REVISION_4_VALIDATION_REPORT.md`](./PHASE_A_REVISION_4_VALIDATION_REPORT.md) and [`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`](./ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md) (Revision 4). This file preserves the historical Revision 3 validation snapshot.

- **Date:** 2026-12-11
- **Validated Baseline Spec:** `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (Revision 3)
- **Mode:** **Design & Static Arithmetic Validation Only** (`backend/`, `mobile/`, `docs/`, `.github/` untouched; Phases B–H tests **`Acceptance criteria defined` — NOT YET EXECUTED**).

---

## 1. Internal Consistency Checks

### 1.1 Circuit Breaker State Transitions (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` §3)
- **Check:** Closed -> Degraded -> Open -> Cooldown Expired -> Active Half-Open Probe Lease -> Recovered Closed OR 2x Re-Open -> Crash Recovery.
- **Validation Result (`PASS — Designed`):**
  1. `closed` (`health = 'unknown'|'healthy'|'degraded'`, `circuit_open_until = NULL`) transitions on `5xx`/timeout/network via atomic `recordFailureAtomic` resetting counter to `1` if `now - last_failure_at > windowMs` else incrementing; opens at `>= threshold` (`cooldown`, `circuit_open_until = now + baseDuration`).
  2. While `circuit_open_until > now`, `RoutingService` excludes Account; delayed concurrent writers hit `circuit_open_until > now` branch leaving cooldown duration un-doubled; `alerts.raiseDeduped` (`1h`) prevents alert storms.
  3. When `circuit_open_until <= now`, first Worker winning `tryAcquireHalfOpenProbe` sets unique `half_open_probe_token` + `half_open_probe_expires_at = now + min(attemptTimeout + 5s, 125s)`. Simultaneous second Worker sees active lease (`0` D1 write if seen in `SELECT`, or `0` rows `RETURNING` if racing SQL) -> skips cleanly without counting an attempt.
  4. On `2xx` -> `resetHealthOnSuccess` gated on `WHERE half_open_probe_token = ?` -> returns cleanly to `'healthy'`. On `5xx`/network -> `recordHalfOpenFailureAtomic` gated on `WHERE half_open_probe_token = ?` -> sets `2x` cooldown capped `3600s` & clears lease. On `401`/`429` -> isolates ONLY `cred.id` + clears lease (`releaseHalfOpenProbeLease`) so sibling healthy keys remain usable without falsely extending Account circuit cooldown.
  5. Stale/crashed Worker lease (`half_open_probe_expires_at <= now`) is automatically reclaimed by the next Worker via `WHERE ... (half_open_probe_expires_at IS NULL OR half_open_probe_expires_at <= ?now)` while old token fails token-fenced cleanup if it wakes late.
  6. **Provider Escalation:** Isolated Account A failures NEVER modify Account B (`WHERE id = accountA.id`). `401`, `429`, disabled Accounts, empty Accounts, and `invalid`-only Accounts NEVER open `providers.circuit_open_until`. When `total_capable >= 2` and the last intact Account trips (`acctResult.opened_circuit && intact_siblings === 0`), `openCircuitOnAllAccountsOutage` opens `providers` immediately using `MIN` Account `circuit_open_until`; `total_capable <= 1` delegates symmetrically per-attempt so single-account thresholds work cleanly.

### 1.2 D1 Write-Budget Arithmetic Proof (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` §5.2)
Let every single `INSERT` / `UPDATE` / `DELETE` change equal `1` unit in `SqliteD1Database.stats.totalChanges` (verified `backend/tests/helpers/d1-sqlite.ts:75-80`):
- **Pre-attempt Ingress & Strategy:**
  `gw_min (1) + gw_daily (0..1) + rotation_state rr (0..1) = 1..3`.
- **Single Failed Half-Open Single-Account Outage Attempt (`F_max`):**
  `tryAcquireHalfOpenProbe (1) + credentials.updateHealth (1) + accounts.recordFailureAtomic (1) + alert('account_unavailable') (1) + providers.recordFailureAtomic (1) + alert('provider_unavailable') (1) + usage_events INSERT (1) + usage_daily UPSERT (1) = 8`.
- **Winning Cold Recovering Half-Open Attempt + Final Ledger (`W_max`):**
  `tryAcquireHalfOpenProbe (1) + cred touch (1) + cred recovery (1) + acct touch (1) + acct recovery (1) + prov recovery (1) + key touch (1) + usage_events (1) + usage_daily (1) + gateway_requests (1) = 10`.
- **Compare Total Upper Bounds for `N = 5` (`M = 0` quota headers):**
  - `5` failed `F_max` attempts exhausted + `gateway_requests`: `3 + 5*8 + 1 = 44`.
  - `4` failed `F_max` attempts + `1` winning `W_max` attempt: `3 + 4*8 + 10 =` **`45`**.
- **Consistent Sub-Bounds Check:**
  - `N = 0` pre-attempt rejection: `1 + 1 = 2` (`3` w/ daily RL).
  - `N = 1` normal warm steady-state success: `1 + 2 + 1 = 4`.
  - `N = 1` cold first-time success: `1 + 3 touches + 2 unknown->healthy + 2 usage + 1 ledger = 9` (`+1` RR = `10`).
  - `N = 5` warm isolated multi-account (`4` x `5xx` w/ `intact_siblings > 0`, pre-touched, `priority`, no un-deduped alerts): `1 + 4*(1 cred + 1 acct + 2 usage) + 2 + 1 = 20`.
  - `N = 5` warm single-account outage (`4` x `5xx` w/ `intact_siblings === 0`, pre-touched, `priority`, no un-deduped alerts): `1 + 4*(1 cred + 1 acct + 1 prov + 2 usage) + 2 + 1 = 24`.
- **Platform Limit Check:** `45` (`+ 0..2` optional 60s-throttled `quota_snapshots` = `47`) remains strictly under Cloudflare Workers D1 Free **`50 queries/invocation`** limit!
- **Cross-Document Check:** Value **`<= 45`** matches identically across `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`, `PHASE_A_DESIGN_CORRECTION_REPORT.md`, `PHASE_A_REVISION_3_FINAL_CHANGELOG.md`, `MASTER_PROMPT_V2_GAP_ALIGNMENT_AUDIT.md`, `PHASE_3_FLUTTER_IMPLEMENTATION_PLAN.md`, `PHASE_3_BACKEND_GAP_ANALYSIS.md`, `PHASE_3_REPOSITORY_INSPECTION.md`, and `/sdcard/Download/RelayNest_Current_Status_and_Handoff.md`. Zero occurrences of stale `33`, `34`, or `<= 35` remain as active budgets.

### 1.3 Account Deletion & Model Eligibility Invariants (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` §§2.2–2.3, §6)
- **Check:** Can any concurrent sequence of `DELETE /accounts/:id`, `PATCH /models/:id`, `POST /models`, or `POST /credentials` create an orphaned Credential, cross-provider Credential/Eligibility, or a `selected_accounts` Model with `0` eligible Accounts?
- **Validation Result (`PASS — Designed`; core SQLite trigger/rollback mechanics confirmed on `:memory:` `node:sqlite`):**
  1. Orphaned / concurrently added Credential -> blocked inside `db.batch()` by `credentials.account_id ON DELETE RESTRICT`.
  2. Cross-provider Credential -> blocked by composite FK `(account_id, provider_id) REFERENCES accounts(id, provider_id)`.
  3. Cross-provider Eligibility -> blocked by `trg_mae_same_provider_ins/upd`.
  4. `selected_accounts` model reduced to `0` eligible accounts by concurrent `DELETE /accounts/:id` (cascading `mae`) OR `PATCH /models/:id` -> aborted atomically inside `db.batch()` by `trg_mae_no_empty_del` / `trg_models_selected_nonempty_*` (`RAISE(ABORT, 'selected_accounts_empty_eligibility')` -> rolls back credential moves & account delete cleanly -> returns **`409 conflict`** regardless of `confirm_last_account=true`).
  5. Deleting Model or Provider (`ProvidersRepository.deleteWithChildren`: `models -> credentials -> accounts -> providers`) removes `models` row BEFORE `mae` cascades -> cleanly allowed without trigger collision.

### 1.4 Account-Level Routing Fairness (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` §7)
- **Check:** Duplicate slot elimination across both multi-Credential AND multi-Model fallback groups.
- **Validation Result (`PASS — Designed`):**
  - Grouping strictly by unique **`account.id`** guarantees `1` Account Slot per eligible Account inside any fallback group or `'auto'`.
  - `round_robin` rotates sorted unique `Account[]` slots via `rr:<modelTarget>`; `Wave 0` emits `1` primary `(m0, c0)` per Account before alternate Credentials (`c1..ck`) or alternate Models (`m1..mj`) in `Wave 1+`.
  - Limitation explicitly documented: within a single Account hosting `>= 2` compatible Models in one fallback group, intra-account Model order is deterministic (`model_row_id ASC`) while cross-Account selection weight is strictly equal (`1 / K`).

### 1.5 Cross-Document Alignment Verification (`8/8` Docs Checked)
All 8 target documents match cleanly on:
- Hierarchy (`Provider -> Account -> Credential`) & `1` synthetic legacy Account per Credential
- `max_per_provider_attempts: 1..5`, default `1`
- Half-open probe lease & multi-account outage escalation rules
- DB trigger + batch concurrency safety for deletion & `model_account_eligibility`
- `1`-slot-per-unique-`account.id` fairness (`round_robin`, `priority`, `LRU`, `LOU`)
- `SUM`/`GROUP BY` usage + non-attributed historical `NULL` + `<= 45` D1 budget
- Backup `v1`/`v2` conflict pre-checks & `credential_restore_supported: false`
- Strict `9`-case connection test isolation (`generic_http` non-mutating)

---

## 2. Mandatory Implementation & Verification Test Suite (`Acceptance criteria defined — NOT YET EXECUTED`)

All tests below MUST be implemented and observed passing (`pnpm typecheck`, `pnpm test` via `node:sqlite`, `pnpm test:workers` inside `workerd`, and `mobile-ci.yml`) during Phases B–H before Phase A gap closure is marked complete:

1. **Migration `0005_accounts.sql` & FK Graph (`Phase B`):** *(Phase 0 renumber from `0004_accounts.sql`; `0004_d1_write_budget.sql` now occupies slot `0004`.)*
   - Populated `0001..0004` copy (incl. duplicate credential labels on one Provider + live AES-256-GCM ciphertexts + historical `usage_*`/`quota_*` + default `max_per_provider_attempts = 1`): verify provider row equality, `COUNT(accounts) === COUNT(credentials)`, byte-for-byte ciphertext + `decryptCredential()` success, `account_id === null` historical usage (`account_bucket = '__legacy_unknown__'`), `PRAGMA foreign_key_check` = `0`, raw `DELETE FROM accounts` w/ credentials throws FK error, `ProvidersRepository.deleteWithChildren` passes cleanly under `PRAGMA foreign_keys = ON`, `routing_policies` keeps `1` default & accepts `1..5` (rejects `0`/`6`).
   - Empty DB `0001..0005` + `workerd-smoke.test.ts` trigger + `db.batch()` rollback check.
2. **Account Circuit Breaker & Half-Open Concurrency (`Phase C`):**
   - Failure window expiration resetting counter to `1`; concurrent closed-circuit failures serialized without double-extending cooldown or emitting duplicate alerts; cooldown expiry + **2 concurrent Workers racing `tryAcquireHalfOpenProbe`** proving exactly 1 probes and 2nd skips with 0 outbound HTTP; crashed lease recovery after `half_open_probe_expires_at <= now`; stale late token failing fenced `resetHealthOnSuccess`/`recordHalfOpenFailureAtomic`; half-open `5xx` `2x` cooldown re-open vs `2xx` recovery; half-open `401`/`429` clearing lease & preserving sibling key usability; Account A circuit-open leaving Account B healthy; multi-account Provider staying open across `429`/disabled/empty/`invalid` while opening `MIN` expiry cleanly once all Circuit-Capable enabled Accounts trip.
3. **Model Listing & KV Cache Invalidation (`Phase C–D`):**
   - `GET /v1/models` parity with `resolveCandidates()` excluding models with 0 credentials, disabled Accounts, disabled credentials, `invalid` credentials, or reassigned away from `selected_accounts`; cache invalidation tests covering every Account/Credential/Model/Eligibility/Provider/Group/Routing/Backup/`401` mutation.
4. **Concurrency-Safe Account Deletion & Model Eligibility (`Phase D`):**
   - Save `selected_accounts` with `[]` or cross-provider Account rejected (`422` + trigger abort).
   - `DELETE /accounts/:id`: `409` w/o reassign; `409` on last `selected_accounts` eligibility **even with `confirm_last_account=true`**; atomic `reassign_to_account_id` + `transfer_model_eligibility=true` preserving decryption; atomic `on_empty_model_eligibility` (`switch_to_all_accounts` | `disable_models`).
   - **Simulated Interleaved Concurrency Tests:** (a) concurrent `PATCH /models/:id` (shrinking allowlist to only deleting Account) racing `DELETE /accounts/:id` aborts atomically (`409`); (b) concurrent `POST /credentials` on deleting Account aborts via `ON DELETE RESTRICT` (`409`); (c) concurrent `POST /models` (`enabled = 1`) racing `confirm_last_account=false` delete rolls back via batch assertion (`409`); (d) concurrent target-account deletion during delete+reassign rolls back cleanly.
5. **Account-First Multi-Model Routing Fairness (`Phase C`):**
   - Multi-account single-provider (`Acct A` w/ 3 creds, `Acct B` w/ 1 cred -> **50/50** `round_robin`); single-account multi-model group (`Acct A` w/ `m1, m2`, `Acct B` w/ `m3` in `'fast-free'` -> **50/50** `round_robin`, zero `2/3` bias; failover tries `Acct B` Wave 0 before `Acct A (m2)`); multi-provider group (`P1: A[m1,m2], B[m1]; P2: C[m4]` -> **33.3% each**); `priority`, `LRU`, `LOU` tie-breakers; `max_per_provider_attempts: 1..5` (default `1`) & `max_total_attempts: 1..5` caps; pre-first-byte vs post-first-byte SSE cutoff.
6. **Usage Attribution & Revised D1 Budget (`Phase E`):**
   - Mid-day credential move (`A1 -> A2`) splits `usage_daily` without rewriting earlier `usage_events`/`usage_daily`/`quota_snapshots` or historical `NULL` (`legacy_unattributed`); `getTodayObservedUsageByCredential` returns exact `SUM` across both rows.
   - `rate-limit-and-budget.test.ts`: verifies `N=0` (`<= 4`), `N=1` warm (`4`), `N=1` half-open (`<= 8` warm / `<= 12` cold), `N=5` warm isolated (`<= 24`), `N=5` warm single-account outage (`<= 28`), and `N=5` worst-case (`4` half-open outage alerts + `1` recovering cold half-open win + daily RL + RR, `M=0` quotas) strictly **`<= 45` D1 writes** and `< 50` statements!
7. **Backup `v1`/`v2` & 9-Case Connection Tests (`Phase D, F`):**
   - `v1` backward-compat preserving `v2` accounts/eligibility; `v2` round-trip warning `credential_restore_supported: false`; `account_provider_mismatch` (`409`), DB `ux_accounts_provider_label` conflict (`409`), empty `selected_accounts` (`422`), batch rollback, KV bust; all 9 connection-test matrix cases (`0` fetches for cases 5–9, `0` mutations on `generic_http` or disabled targets, sibling isolation).
8. **Flutter Pre-Stage-5 Account UI & CI (`Phase G–H`):**
   - Unit + widget tests for `Provider -> Account -> Credential`, reassign/delete/test guards, `generic_http` test disabled, `flutter analyze --fatal-infos` (0 issues), `flutter test`, `flutter build apk --debug`.
