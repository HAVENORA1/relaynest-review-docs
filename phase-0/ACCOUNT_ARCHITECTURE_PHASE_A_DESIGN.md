# RelayNest — Phase A Design & Migration Plan (Account Architecture Gap Closure — Revision 6 + Phase 0 Reconciliation)

- **Date:** 2026-12-11
- **Status:** **DESIGN ONLY — NOT IMPLEMENTED (`0005_accounts.sql` NOT CREATED; Phase 0 Reconciled Against `HAVENORA1/RelayNest` `857a37aa` + `0004_d1_write_budget.sql` — Awaiting Phase 2A Authorization After Phase 1B)**
- **Boundary Confirmation:** Strictly **design-only**. Zero edits to `backend/` runtime/migrations, `mobile/`, `docs/00-master-spec.md`, or `.github/`. `backend/migrations/0005_accounts.sql` has **NOT** been created or applied. Phase 2A (Phases B–H) and Flutter Stages 5–7 have **NOT** started.
- **Verification Discipline Used Throughout This Document (`3`-Way Strict Labels):**
  - **`VERIFIED`:** Inspected directly in frozen code (`67a99b8b...` / `8e9979af...`) or executed locally and observed passing (`pnpm test`, `PHASE_A_SQLITE_PROTOTYPE_TEST.sql` on `sqlite3 3.44.5` & `node:sqlite 3.54.1`).
  - **`DESIGNED`:** Proposed schema/logic/budget specified cleanly in this document (`NOT YET IMPLEMENTED`).
  - **`NOT EXECUTED` (Runtime / CI Pending):** Concrete acceptance tests and Cloudflare D1 / `workerd` runtime measurements (`meta.rows_written`, `meta.rows_read`) scoped for Phases B–H (`NOT YET RUN`).
- **Locked Owner Decisions (Confirmed 2026-12-10):**
  1. **Legacy Backfill Mapping:** `1` isolated synthetic legacy Account per existing Credential (`acct_leg_<credId>`), never silently merging distinct legacy credentials.
  2. **`max_per_provider_attempts`:** Raise allowed range to `1..5`; keep existing seeded/default value at **`1`**.
  3. **Execution Gate:** Complete Phase A design review and receive explicit owner approval before writing Phase B–H code or migrations.

---

## 1. Verified Repository & Code Baseline (Reconciled in Phase 0)

| Item | Verified Baseline | Evidence |
|---|---|---|
| **Backend Remote (`HAVENORA1/RelayNest`, `main`)** | `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca` *(atop prior frozen `67a99b8b81f90b216b7928f7f19e963e81f54e03`)* | Includes committed migrations **`0001_init.sql`**, **`0002_seed_defaults.sql`**, **`0003_circuit_window.sql`**, and **`0004_d1_write_budget.sql`** (`d1_write_budget_daily` + `d1_write_reservations`), plus inactive `accounts` stubs in `d1-write-accounting.ts` (`accountsSchemaActive` currently `false`). CI Run `48750851533` PASS (`48/48` Node, `4/4` `workerd`, `wrangler deploy --dry-run` `576.90 KiB`). *(Note: `67a99b8b...` was the historical pre-D1-guard baseline when Phase A Rev 1–6 was authored.)* |
| **Flutter Remote (`HAVENORA1/Tikala`, `main`)** | `8e9979af99308d2d123fa9ed6cb1a96627a9fc31` (`code: 3c0123808dd15e8a34b7328fc5ee1b2db7e05930`) | `MOBILE_TREE=4eeccf0285146010d69b93c4cfb77e38df0c72e5`; Stage 0–4 + Safety Follow-Up passing CI Run `48562247495` (`111/111` tests, `0` analyzer issues). Stages 5–7 **NOT STARTED**. |
| **Backend Node Tests (`pnpm typecheck && pnpm test`)** | **PASS (`9/9` files, `48/48` tests)** | `Node v26.13.1`, `pnpm 12.22.0`, `Vitest` (`node:sqlite` + mocks) on `857a37aa`. `pnpm test:workers` (`workerd`) executes on Linux CI only (`NOT VERIFIED` locally on `android arm64`). |
| **Encryption AAD (`EncryptionService.buildAad`)** | Bound to `(providerId, credentialId)` | `backend/src/services/encryption.service.ts:22-24` excludes `accountId`. Backfilling legacy accounts and reassigning credentials between Accounts **of the same Provider** preserves AES-256-GCM decryption without modifying ciphertexts. |
| **SQLite Transaction & Trigger Prototype (`PHASE_A_SQLITE_PROTOTYPE_TEST.sql`)** | **PASS (`sqlite3 3.44.5` & `node:sqlite 3.54.1`)** | Executed `PHASE_A_SQLITE_PROTOTYPE_TEST.sql` across `9` reproducible cases (composite FK, `ON DELETE RESTRICT`, trigger-blocked empty/cross-provider `selected_accounts`, last-account batch rollback, `deleteWithChildren` order, `PRAGMA foreign_key_check = 0` rows). Full evidence in `PHASE_A_SQLITE_PROTOTYPE_TEST_REPORT.md`. *(Cloudflare remote D1 / `workerd` remains `NOT VERIFIED` until Phase B CI.)* |

---

## 2. Target Hierarchy & Schema (`0005_accounts.sql` — `DESIGN ONLY`, Not Created)

*(Phase 0 Migration Renumbering: Previously written as `0004_accounts.sql` before `0004_d1_write_budget.sql` was merged in `857a37aa`; renumbered cleanly to **`0005_accounts.sql`** without creating any SQL file yet.)*

```
Provider (upstream service integration, e.g., Groq, OpenRouter, Gemini, Cerebras)
  └── Account (independently authorized upstream account under 1 Provider; circuit + half-open probe lease + priority + safe label/owner_note)
        └── Credential (AES-256-GCM API key bound by composite FK to Account & Provider; key health/cooldown/last_used_at)
```

### 2.1 `accounts` Table (Adds Half-Open Lease Columns & Provider Lock Index)
```sql
CREATE TABLE IF NOT EXISTS accounts (
  id                         TEXT PRIMARY KEY,
  provider_id                TEXT NOT NULL REFERENCES providers(id) ON DELETE CASCADE,
  label                      TEXT NOT NULL,
  owner_note                 TEXT,
  priority                   INTEGER NOT NULL DEFAULT 100 CHECK (priority BETWEEN 1 AND 10000),
  enabled                    INTEGER NOT NULL DEFAULT 1 CHECK (enabled IN (0,1)),
  health_status              TEXT NOT NULL DEFAULT 'unknown'
                             CHECK (health_status IN ('healthy','degraded','cooldown','invalid','unknown')),
  circuit_open_until         INTEGER,
  half_open_probe_token      TEXT,
  half_open_probe_expires_at INTEGER,
  consecutive_failures       INTEGER NOT NULL DEFAULT 0,
  last_failure_at            INTEGER,
  last_used_at               INTEGER,
  last_error_code            TEXT,
  last_health_check_at       INTEGER,
  created_at                 INTEGER NOT NULL,
  updated_at                 INTEGER NOT NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS ux_accounts_provider_label ON accounts(provider_id, lower(label));
CREATE UNIQUE INDEX IF NOT EXISTS ux_accounts_id_provider ON accounts(id, provider_id);
CREATE INDEX IF NOT EXISTS idx_accounts_provider_enabled ON accounts(provider_id, enabled, priority, id);
CREATE INDEX IF NOT EXISTS idx_accounts_circuit ON accounts(circuit_open_until, half_open_probe_expires_at);
```
- **Privacy Invariant:** Stores only safe owner `label` (`1..80` trimmed chars) and optional non-secret `owner_note` (`<= 256` chars). Zero passwords, emails, OAuth tokens, or API secrets.
- **`half_open_probe_token` & `half_open_probe_expires_at`:** Nullable lease columns enforcing single-Worker half-open probing across distributed Worker isolates (`Section 3.3`).

### 2.2 `credentials` Rebuild (`ON DELETE RESTRICT` + Composite Provider Lock)
- Rebuilt via `credentials_new` -> copy -> drop -> rename -> indexes:
  - `account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT`
  - `provider_id TEXT NOT NULL REFERENCES providers(id) ON DELETE CASCADE`
  - `FOREIGN KEY (account_id, provider_id) REFERENCES accounts(id, provider_id) ON DELETE RESTRICT`
  - Indexes: `idx_credentials_provider(provider_id, enabled)`, `idx_credentials_cooldown(cooldown_until)`, `idx_credentials_account(account_id, enabled)`.
- **1:1 Synthetic Legacy Account Backfill:**
  - `id`: `'acct_leg_' || c.id`
  - `label`: `'Legacy account ' || ROW_NUMBER() OVER (PARTITION BY c.provider_id ORDER BY c.created_at ASC, c.id ASC) || ' (' || substr(c.label, 1, 48) || ')'` (`<= 69` chars; guaranteed unique under `ux_accounts_provider_label`).
  - Copies all credential ciphertext/key/health/timestamp columns verbatim.

### 2.3 Model Eligibility Schema & DB Invariant Triggers (`Section 6` Details)
- `ALTER TABLE models ADD COLUMN eligibility_mode TEXT NOT NULL DEFAULT 'all_accounts' CHECK (eligibility_mode IN ('all_accounts','selected_accounts'));`
- ```sql
  CREATE TABLE IF NOT EXISTS model_account_eligibility (
    model_id   TEXT NOT NULL REFERENCES models(id) ON DELETE CASCADE,
    account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    created_at INTEGER NOT NULL,
    PRIMARY KEY (model_id, account_id)
  );
  CREATE INDEX IF NOT EXISTS idx_mae_account ON model_account_eligibility(account_id);
  ```
- **Database Triggers Enforced Inside Every Transaction (`db.batch()`):**
  1. `trg_mae_same_provider_ins` & `trg_mae_same_provider_upd`: `BEFORE INSERT/UPDATE ON model_account_eligibility` aborts (`'mae_provider_mismatch'`) whenever `models.provider_id IS NOT accounts.provider_id`.
  2. `trg_models_selected_nonempty_ins` & `trg_models_selected_nonempty_upd`: `BEFORE INSERT` / `BEFORE UPDATE OF eligibility_mode ON models` aborts (`'selected_accounts_empty_eligibility'`) whenever `NEW.eligibility_mode = 'selected_accounts'` has `0` rows in `model_account_eligibility`. *(Create path inserts `models` as `'all_accounts'`, inserts `mae` rows, then flips `eligibility_mode = 'selected_accounts'` inside one atomic `db.batch()`, never exposing an invalid intermediate state outside the transaction.)*
  3. `trg_mae_no_empty_del`: `AFTER DELETE ON model_account_eligibility` (covering both direct `DELETE` and `ON DELETE CASCADE` from `accounts`!) aborts (`'selected_accounts_empty_eligibility'`) if any still-existing model has `eligibility_mode = 'selected_accounts'` and `0` remaining rows in `model_account_eligibility`. Deleting the `models` row first cleanly skips this trigger because the `models` row no longer exists!

### 2.4 Usage, Quotas & Persistent D1 Write-Budget Compatibility (`Phase 0 Reconciled`)
- `ALTER TABLE usage_events ADD COLUMN account_id TEXT;` + `idx_usage_events_account_time(account_id, created_at)` (`usage_events` INSERT rises from `7` to `8` physical B-tree writes).
- `ALTER TABLE quota_snapshots ADD COLUMN account_id TEXT;` + `idx_quota_snapshots_account(account_id, metric, observed_at)` (`quota_snapshots` INSERT rises from `3` to `4` physical B-tree writes).
- Rebuild `usage_daily` with `account_id TEXT` (historical rows preserved **`NULL`**), `account_bucket TEXT NOT NULL` (`'__legacy_unknown__'` historical, `account_id` new), `PRIMARY KEY (date, provider_id, account_bucket, credential_id)`, indexes `idx_usage_daily_provider`, `idx_usage_daily_account`, `idx_usage_daily_cred_date` (`5` cold B-tree writes, `1` warm `DO UPDATE`).
- **Committed `0004_d1_write_budget.sql` Supersedes Rev 6 Bucket Draft (`857a37aa` Reconciliation Note):**
  - Revision 6 originally proposed creating `d1_write_budget_daily (..., res_b0, res_b0_window, res_b1, res_b1_window, ...)` inside the accounts migration without `d1_write_reservations`.
  - **`HAVENORA1/RelayNest` `main` (`857a37aa`) ALREADY committed `0004_d1_write_budget.sql`**, which implements persistent `d1_write_budget_daily (utc_date, reserved_writes, observed_writes, estimated_writes, highest_stage_alert, updated_at)` **plus** lease-based `d1_write_reservations` (`expires_at`, SSE heartbeats, crash recovery, `idx_d1_write_reservations_recover`), wired to `WriteBudgetService`, `WriteBudgetRepository`, `TrackedD1Database`, and `d1-write-accounting.ts`.
  - **Binding Phase 2A Rule:** **`0004_d1_write_budget.sql` remains unchanged, and `0005_accounts.sql` MUST NOT recreate or alter `d1_write_budget_daily` or `d1_write_reservations`.** The SQL block below shows the *historical Revision 6 bucket draft* kept for reference only while preserving Revision 6's persistence, single-Worker stage CAS, SSE protection, and UTC rollover guarantees atop `0004_d1_write_budget.sql`:
  ```sql
  -- [SUPERSEDED BY COMMITTED 0004_d1_write_budget.sql — DO NOT PUT IN 0005_accounts.sql]
  -- Historical Rev 6 bucket draft (superseded by reserved_writes + d1_write_reservations):
  CREATE TABLE IF NOT EXISTS d1_write_budget_daily (
    utc_date            TEXT PRIMARY KEY,
    observed_writes     INTEGER NOT NULL DEFAULT 0,
    estimated_writes    INTEGER NOT NULL DEFAULT 0,
    res_b0              INTEGER NOT NULL DEFAULT 0,
    res_b0_window       INTEGER NOT NULL DEFAULT 0,
    res_b1              INTEGER NOT NULL DEFAULT 0,
    res_b1_window       INTEGER NOT NULL DEFAULT 0,
    highest_stage_alert INTEGER NOT NULL DEFAULT 0,
    updated_at          INTEGER NOT NULL
  );
  ```
  *(Note: Committed `d1_write_budget_daily` in `0004_d1_write_budget.sql` still has zero secondary indexes: `2` B-trees cold/`1` warm per update, while `d1_write_reservations` adds `reserveCost = 6`, `reconcileCost = 3`, and `2` B-trees per SSE heartbeat.)*

### 2.5 `routing_policies` Limit Revision
- Rebuild `routing_policies` keeping all values/defaults unchanged, raising only `CHECK (max_per_provider_attempts BETWEEN 1 AND 5)` (`DEFAULT 1` preserved); update `RoutingUpdateSchema` (`admin.schema.ts:237`) `.max(2)` -> `.max(5)`.

---

## 3. Account Circuit Breaker, Half-Open Concurrency & Provider Escalation (`Designed`)

Reuses active `routing_policies`: `circuit_failure_threshold` (`1..50`, default `5`), `circuit_window_seconds` (`60..3600`, default `300`), `circuit_cooldown_seconds` (`30..3600`, default `300`, capped by `MAX_BACKOFF_SECONDS = 3600`).

### 3.1 Failure Classification Matrix (Strict Account vs Provider Isolation)

| Failure / Signal Class | Credential State | Account State | Provider State |
|---|---|---|---|
| **Account-Specific Auth Failure (`401` / `403`, `credentialInvalid === true`)** | **ONLY** tested `cred.id` -> `'invalid'`, `consecutive_failures + 1`, deduped alert `credential_invalid` + KV cache bust | Circuit & `failures` untouched; active half-open lease (if any) released via `releaseHalfOpenProbeLease(accountId, token)` so sibling healthy keys remain usable | **UNTOUCHED** (`0` writes) |
| **Account-Specific Quota / Rate Limit (`429` / `RESOURCE_EXHAUSTED`)** | **ONLY** `cred.id` -> `'cooldown'`, `cooldown_until = now + clampCooldown * 1000`, alert `provider_rate_limited` | Circuit & `failures` untouched; active half-open lease (if any) released so cooldown does not lock sibling keys; Account stays an intact sibling | **UNTOUCHED** (`0` writes; NEVER opens provider circuit) |
| **Transient Upstream / Network / Timeout (`< threshold`, `err.retryable === true`, e.g., `5xx`, `502` network, `504` timeout)** | `cred.id` -> `'degraded'`, `consecutive_failures + 1` | Atomic `recordFailureAtomic` sets `health_status = 'degraded'`, increments/resets window count (`last_failure_at`), `circuit_open_until = NULL` | If **`totalCircuitCapableAccounts >= 2`**: **UNTOUCHED**. Only if single Circuit-Capable Account (`=== 1`): mirrors `'degraded'` progression |
| **Account Circuit Trip (`>= threshold` within `windowMs`) or Half-Open Probe `5xx`/Network Failure** | `cred.id` -> `'degraded'` | `health_status = 'cooldown'`, opens `circuit_open_until = now + min(3600s, cooldown)` (or `2x` cooldown on half-open probe failure), clears probe lease, raises deduped `account_unavailable` | **Provider-Wide Outage Check (Section 3.4):** Escalates `providers.circuit_open_until` **ONLY** when **`intact_siblings === 0`** (ALL Circuit-Capable enabled Accounts now have open `5xx`/network circuits!) |
| **Upstream `2xx` Success** | Clears `'degraded'`/`'cooldown'`/`>0` failures -> `'healthy'` + hourly `last_used_at` touch | `resetHealthOnSuccess` (token-guarded if half-open probe) clears `health_status = 'healthy'`, `failures = 0`, `circuit_open_until = NULL`, `last_failure_at = NULL`, probe lease + hourly `last_used_at` touch | Clears `providers` circuit/health (`resetHealthOnSuccess`) ONLY if Provider had `failures > 0`, non-`'healthy'`, or `circuit_open_until != NULL` |

### 3.2 Atomic Closed-Circuit Failure Updates (`AccountsRepository.recordFailureAtomic`)
When a closed-circuit request fails with retryable `5xx` / timeout / network error (`expectedProbeToken === undefined`):
```sql
UPDATE accounts
SET
  consecutive_failures = CASE
    WHEN last_failure_at IS NULL OR (?now - last_failure_at) > ?windowMs THEN 1
    ELSE consecutive_failures + 1
  END,
  last_failure_at = ?now,
  last_error_code = ?errorCode,
  updated_at = ?now,
  circuit_open_until = CASE
    WHEN circuit_open_until IS NOT NULL AND circuit_open_until > ?now
      THEN circuit_open_until
    WHEN (CASE WHEN last_failure_at IS NULL OR (?now - last_failure_at) > ?windowMs THEN 1 ELSE consecutive_failures + 1 END) >= ?threshold
      THEN ?now + ?baseDuration
    ELSE NULL
  END,
  health_status = CASE
    WHEN (circuit_open_until IS NOT NULL AND circuit_open_until > ?now)
      OR (CASE WHEN last_failure_at IS NULL OR (?now - last_failure_at) > ?windowMs THEN 1 ELSE consecutive_failures + 1 END) >= ?threshold
      THEN 'cooldown'
    ELSE 'degraded'
  END
WHERE id = ?accountId
  AND (circuit_open_until IS NULL OR circuit_open_until > ?now)
  AND (half_open_probe_expires_at IS NULL OR half_open_probe_expires_at <= ?now)
RETURNING consecutive_failures, circuit_open_until, health_status
```
- **Concurrent closed failures:** Serialized inside D1 row lock; if Worker 1 crosses threshold (`circuit_open_until = now + baseDuration`), in-flight Worker 2 keeps `circuit_open_until` intact via Branch 1 (`> ?now`) without double-extending cooldown, and `alertsService.raiseDeduped` (`1h` dedupe) emits at most `1` alert.

### 3.3 Concurrency-Safe Half-Open Single-Probe Lease Mechanism
Revision 2 allowed all concurrent Workers after `circuit_open_until <= now` to probe simultaneously. Revision 3 prevents half-open thundering herds using an atomic DB lease in `accounts`:

1. **Lease Duration Derivation:**
   `probeLeaseMs = Math.min(effectiveAttemptTimeoutMs + 5_000, 125_000)` (bounded slightly above the attempt's `AbortController` timeout + `5s` overhead for D1/Worker jitter, max `125s`).
2. **Routing Admission (`RoutingService`):**
   - Closed (`circuit_open_until === null`): Admitted immediately (`requiresHalfOpenProbe = false`).
   - Open (`circuit_open_until > now`): Rejected; tracks `circuit_open_until` in `earliestRetryAt`.
   - Expired cooldown (`circuit_open_until !== null && circuit_open_until <= now`):
     - If `half_open_probe_token !== null && half_open_probe_expires_at !== null && half_open_probe_expires_at > now`: **Active probe already owned by another Worker -> REJECT / DEFER cleanly** (`skip Account`, track `Math.max(now + 1000, half_open_probe_expires_at)` in `earliestRetryAt`, **`0` D1 lease writes!**).
     - Otherwise (unclaimed or **stale crashed lease** `half_open_probe_expires_at <= now`): Admit candidate flagged **`requiresHalfOpenProbe = true`**.
3. **Just-In-Time Atomic Lease Acquisition (`ExecutionService`, immediately before outbound attempt):**
   Generate `probeToken = 'prb_' + crypto.randomUUID()` and execute:
   ```sql
   UPDATE accounts
   SET
     half_open_probe_token = ?probeToken,
     half_open_probe_expires_at = ?leaseExpiresAt,
     updated_at = ?now
   WHERE id = ?accountId
     AND circuit_open_until IS NOT NULL
     AND circuit_open_until <= ?now
     AND (half_open_probe_expires_at IS NULL OR half_open_probe_expires_at <= ?now)
   RETURNING id, half_open_probe_token
   ```
   - **Won lease (`1` row returned):** Only this Worker dispatches outbound `fetch` for that Account.
   - **Lost race (`0` rows returned):** Another Worker acquired the probe first between `SELECT` and `UPDATE`; this Worker skips this candidate cleanly **without** incrementing `attempts` or `providerAttemptCounts` and tries the next candidate (`sibling Account` / `fallback Provider`).
   - **Pre-fetch abort / SSRF rejection before `fetch()`:** `finally` block releases lease (`releaseHalfOpenProbeLease(accountId, probeToken)`) so waiters aren't stalled.
4. **Lease Completion & Crash Recovery (`Expected Token Fencing`):**
   - **Half-open Probe `2xx` Success:** Executes `resetHealthOnSuccess(accountId, now, probeToken)`:
     `UPDATE accounts SET health_status = 'healthy', consecutive_failures = 0, circuit_open_until = NULL, half_open_probe_token = NULL, half_open_probe_expires_at = NULL, last_error_code = NULL, last_failure_at = NULL, updated_at = ? WHERE id = ? AND half_open_probe_token = ?`.
     Stale delayed Workers whose lease already expired and got stolen cannot clear the newer owner's circuit state!
   - **Half-open Probe `5xx`/Timeout/Network Failure:** Executes `recordHalfOpenFailureAtomic(accountId, probeToken, ...)`:
     `UPDATE accounts SET consecutive_failures = consecutive_failures + 1, last_failure_at = ?now, last_error_code = ?err, circuit_open_until = ?now + ?doubleDuration, health_status = 'cooldown', half_open_probe_token = NULL, half_open_probe_expires_at = NULL, updated_at = ?now WHERE id = ?accountId AND half_open_probe_token = ?probeToken RETURNING ...`.
     Re-opens circuit at **`2x` `circuit_cooldown_seconds`** (capped at `3600s`) and frees/clears the lease token cleanly.
   - **Half-open Probe `401` / `429`:** Marks only `cred.id` `'invalid'` / key `'cooldown'`, calls `releaseHalfOpenProbeLease(accountId, probeToken)` (so sibling keys or future requests remain unblocked without falsely extending transport `5xx` cooldown).
   - **Worker Crash / Isolate Kill Mid-Probe:** Because `half_open_probe_expires_at` is persisted in D1 (`attemptTimeoutMs + 5s`), no background sweep is needed; once `now >= half_open_probe_expires_at`, the atomic `UPDATE ... WHERE ... (half_open_probe_expires_at IS NULL OR half_open_probe_expires_at <= ?now)` automatically revokes stale ownership and issues a fresh `probeToken` to the next recovering Worker!

### 3.4 Exact Provider-Wide Escalation & Multiple-Account Threshold Rules
Define **Circuit-Capable Accounts (`C_P`)** on `provider_id`:
`enabled = 1 AND health_status != 'invalid' AND EXISTS (SELECT 1 FROM credentials c WHERE c.account_id = a.id AND c.enabled = 1 AND c.health_status != 'invalid')`.
*(Excludes disabled Accounts, Accounts with 0 credentials, and Accounts with only `invalid` keys — while preserving enabled Accounts whose valid credentials are temporarily in `429` cooldown as intact capacity!)*

After Account `A` suffers a retryable `5xx` / timeout / network failure:
1. Query BOTH `total_capable` (`COUNT(*) FROM C_P`) and `intact_siblings` (`COUNT(*) FROM C_P WHERE id != A AND (circuit_open_until IS NULL OR circuit_open_until <= now)`).
2. **Case 1 — `total_capable >= 2` (Multi-Account Provider):**
   - While `intact_siblings > 0`: **NEVER** increment `providers.consecutive_failures` or open `providers.circuit_open_until`. Account A's isolated outage leaves Account B and Provider `P` `'healthy'`.
   - When **`acctResult.opened_circuit === true` (i.e., `circuit_open_until > now`) AND `intact_siblings === 0`** (meaning every Circuit-Capable Account on `P` — e.g., Accounts A, B, and C each after crossing `circuit_failure_threshold` — now has an open `5xx`/network circuit):
     Atomically set `providers` circuit OPEN via `ProvidersRepository.openCircuitOnAllAccountsOutage(providerId, { now, circuitOpenUntil, openAccountCount, errorCode })`, setting:
     - `circuit_open_until = COALESCE((SELECT MIN(circuit_open_until) FROM accounts WHERE provider_id = ? AND enabled = 1 AND health_status != 'invalid' AND circuit_open_until > ?), ?acctCircuitOpenUntil)` *(ensures Provider unblocks at the exact moment its earliest recovering Account can half-open probe!)*
     - `health_status = 'cooldown'`, `consecutive_failures = openAccountCount`, `last_error_code = ?errorCode`, raising deduped `provider_unavailable` critical alert!
     *(Fixes Revision 2's bug where `providers.recordFailureAtomic` saw `1` call instead of `threshold` when the last sibling opened!)*
3. **Case 2 — `total_capable <= 1` (Single-Account Provider):**
   - Runs `providersRepo.recordFailureAtomic` cleanly on every `5xx`/network attempt of that sole Account so failure `1..threshold-1` updates `degraded`, failure `threshold` opens both Account and Provider simultaneously, and half-open `5xx` probe doubles both cleanly.

---

## 4. Public Model Availability & KV Cache Invalidation (`Designed`)

Unchanged from Revision 2 hardening and carried forward intact:
- **Shared Configured-Path Helper (`RoutingService`):** Both `RoutingService.listPublicModels()` (`GET /v1/models`) and `RoutingService.resolveCandidates()` evaluate the exact same configured-path predicate: enabled Group + enabled Provider + enabled Model + adapter/model capability floor + `free_only` + **`>= 1` enabled non-`invalid` Credential under an enabled eligible Account** matching `eligibility_mode` / `model_account_eligibility`.
- Models whose Accounts are disabled, empty, excluded by `selected_accounts`, or holding only disabled/`invalid` credentials are **never** advertised by `GET /v1/models`.
- **Mandatory KV Cache Invalidation (`invalidatePublicModelsCache(this.env.KV)`):** Fires on all Provider writes/deletes, Account create/update/delete, Credential add/update/**reassignment**/delete/`test`, Account test changing credential state, runtime `401/403` `'invalid'` transitions, Model & Eligibility updates, Group writes, Routing `free_only`/`auto_routing_enabled` toggles, and live Backup imports.

---

## 5. Usage Attribution & Separated D1 Metrics Budget (`Designed`)

### 5.1 Usage & Quota Queries (`UsageRepository`, `QuotaService`)
1. Attempt-time `account_id` is stored directly on `usage_events`, `usage_daily` (`account_bucket = account_id`), and `quota_snapshots` without rewriting historical `NULL` or pre-reassignment rows.
2. `UsageRepository.getTodayObservedUsageByCredential(dateStr)`: fixes `usage.repository.ts:183` to aggregate `SELECT credential_id, COALESCE(SUM(attempts_count), 0) AS attempts_count FROM usage_daily WHERE date = ? GROUP BY credential_id`.
3. `UsageRepository.getTodayObservedUsageByAccount(dateStr)`: aggregates `SELECT account_id, COALESCE(SUM(attempts_count), 0) AS attempts_count FROM usage_daily WHERE date = ? AND account_id IS NOT NULL GROUP BY account_id`.
4. `UsageRepository.summarizeUsage('account')`: returns `SUM(...) GROUP BY account_id` labeling `account_id IS NULL` rows as `attribution_status: 'legacy_unattributed'`.
5. `QuotaService.listCredentialQuotas()`: includes `account_id` + per-snapshot `captured_account_id` without ever pooling separate credentials additively.

### 5.2 Distinction Between Cloudflare D1 Metrics (`A`, `B`, `C`)
Revision 3 compared row changes (`45 + 2 = 47`) against Cloudflare's `50` queries/invocation cap while ignoring `SELECT` calls and `db.batch()` metering. Revision 4 separates all **three distinct measurements** strictly per official Cloudflare documentation (`developers.cloudflare.com`):

| Metric | Definition & Metering Rule | Official Cloudflare D1 / Workers Limits |
|---|---|---|
| **Metric A: D1 API Calls / Queries per Invocation** | Number of `stmt.all/first/run()` **plus `db.batch([...])` calls** executed during 1 Worker request. **Official rule:** an entire `db.batch()` call counts as **ONLY `1` query** against this invocation limit (individual per-statement bounds of `100 KB` SQL length, `100` bound params, `30s` duration, `50 MB` result still apply). | **Workers Free:** `50` queries/invocation (`Too many API requests by single Worker invocation` above `50`)<br>**Workers Paid:** `1,000` queries/invocation |
| **Metric B: Database Row Changes (`totalChanges`)** | SQLite/Vitest `SqliteD1Database.stats.totalChanges` — logical count of rows mutated (`INSERT`/`UPDATE`/`DELETE`) across all statements **inside** batches and standalone writes. Used by backend tests (`rate-limit-and-budget.test.ts`), not an invocation limit itself. | Tested in Node/Vitest; drives physical writes under Metric C. |
| **Metric C: D1 Billing (`rows_read` & `rows_written`)** | Returned in D1 `meta.rows_read` / `meta.rows_written`. **`rows_read`** counts **rows scanned** by queries/scans (`settings.listAll()` scans `~29` rows). **`rows_written`** counts **table rows PLUS affected secondary index entries** (`INSERT`/`UPDATE`/`DELETE` on tables with `N` indexes multiplies `rows_written`). | **Workers Free:** `5,000,000 rows_read/day`, `100,000 rows_written/day` (resets `00:00 UTC`)<br>**Workers Paid:** `25B rows_read/mo`, `50M rows_written/mo` |

### 5.3 Audit Finding & Design-Level Correction for Metric A (`Why Unbatched Phase 2 Exceeded 50`)
Auditing `auth.middleware.ts`, `rate-limit.middleware.ts`, `rate-limit.service.ts:128-190`, `gateway.routes.ts:34-37`, `execution.service.ts:56-73`, `routing.service.ts`, `alerts.service.ts`, `quota.service.ts`, and `container.ts:105-136` reveals:
- **Unbatched Legacy Count on `N = 5` Worst-Case (`<= 87` API calls -> EXCEEDS Free `50` limit!):**
  - `1` gateway auth (`keysRepo`) + `12` individual `settings` key SELECTs (`3` in rate-limit middleware constructing its own `SettingsService`, `2` in `gateway.routes`, `7` in `execution.service`) + `1–2` rate-limit slots + `1` `routing_policies` + `5–7` unbatched `RoutingService` queries = **`20–23` D1 API calls BEFORE Attempt 1 starts**, PLUS up to `10` D1 calls per failed outage attempt (`halfOpenLease` + `cred` + `acct` + `siblingCount` + `2` provider/acct alert dedupe check+insert pairs + `prov` + `usage` batch), PLUS `16` separate D1 calls in `QuotaService.saveSnapshots` (`shouldShedTelemetry` x4 + `M=2` metric check/insert/thresholds/alerts) = **up to `87` D1 API calls!**
- **Smallest Non-Breaking Design-Level Batching Correction (`Designed` for Phases B–E, Zero Public API Changes):**
  1. **Single Per-Request Cached `settings.listAll()` (`container.ts` + shared across middleware & route handler):** `1` `SELECT * FROM settings` per request replaces `12–15` single-key `settings` round-trips across `rate-limit`, `gateway.routes`, `execution`, `shouldShedTelemetry`, and `alerts`.
  2. **Batched Routing Reads (`RoutingService`):** Bundle `[routingPolicy, groupCheck, candidateMembers]` in **Batch 1 (`1` API call)** and `[accountsByProviders, maeByModels, credsByProviders, optional LOU usage]` in **Batch 2 (`1` API call)**, plus `0..1` `nextRoundRobinIndex`.
  3. **Batched Failure Handling (`FallbackService` + `ExecutionService`):** Execute `[credUpdateHealth, acctRecordFailureAtomic RETURNING]` in **`1` `db.batch()`**, followed by `[conditional UPDATE providers ... WHERE NOT EXISTS (... intact_siblings), conditional alert INSERT ... SELECT WHERE NOT EXISTS, conditional alert INSERT ... SELECT WHERE NOT EXISTS, usage_events INSERT, usage_daily UPSERT]` in **`1` `db.batch()`** (eliminating separate `countCircuitSiblings` & `hasRecentOpenAlert` SELECT round-trips!).
  4. **Batched Winning Outcome & Optional Quotas / Budget Reconcile:** Combine `[cold touches + recovery resets + usage_events + usage_daily + gateway_requests + (optional budget Reconcile UPDATE when guard enabled)]` into **`1` `db.batch()`**, and when optional `quotaSnapshots` exist (`M <= 2`), run throttled quota `INSERT ... SELECT WHERE NOT EXISTS (... < 60s)` + conditional threshold alert inserts in **`1` `db.batch()`**. When `security.d1_write_guard_enabled = true`, the upfront **`d1_write_budget_daily` atomic `Reserve`** (`1` query) replaces the legacy `[gwSummary, attemptSummary]` batch read (`0` net increase in worst-case Metric A API calls!).

### 5.4 Scenario Calculations (`Metric A` API Calls & `Metric B` Row Changes — `DESIGNED`, `NOT EXECUTED`)

*(Assumes shared per-request container after Phase B–E batching; Base Overhead before attempt loop = `1 (auth) + 1 (settings.listAll) + 1..2 (gw:/gw_daily:) + 2 (Routing Batches 1 & 2) + 0..1 (round_robin) + 1 (final outcome/ledger batch) = 6` default, up to `8` max. With `security.d1_write_guard_enabled = true`: `Reserve` replaces legacy `shed batch` on `M>0` `[+0/-1 net Metric A vs +1 on M=0]`, and `Reserve + Reconcile` adds **`+2` Metric B** `totalChanges`.)*

| Scenario (`N` attempts) | Exact Metric A Breakdown (D1 API Calls / Queries) | Metric A Total (`guard=off` / `guard=on`) | Metric B Breakdown (`totalChanges` Row Changes) | Metric B (`guard=off` / `guard=on`) |
|---|---|---|---|---|
| **`N = 0`** (post-RL `400`/`404` validation fail) | `1 auth + 1 settings + 1 rl + 0..1 daily_rl + 0..1 group/routing + 1 gw_req (+0..1 reserve)` | **`4–6` / `5–7`** | `1 rl + 0..1 daily_rl + 1 gw_req (+2 ledger)` | **`2` (`3` daily) / `4` (`5` daily)** |
| **`N = 1` Normal Warm Success** (`M = 0`, `priority`, `daily = off`) | `6 Base (+ 1 Reserve if guard=on; Reconcile batched in final batch)` | **`6` / `7`** | `1 rl + 2 usage + 1 gw_req (+2 ledger)` | **`4` / `6`** *(cold: `9` / `11`)* |
| **`N = 1` Normal + `M = 2` Quotas + `d1_write_guard` + RR + daily** | `8 Max Base + 1 Reserve [replaces shed batch] + 1 quota batch` | **`9–10` / `10`** | `4 + 1 daily + 1 RR + (0..5 cold/recov) + 4 (2 quota + 2 alert) + 2 ledger` | **`6–15` / `8–17`** |
| **`N = 1` Half-Open Probe Recovery** (`M = 0`, `priority`, `daily = off`) | `6 Base + 1 tryAcquireHalfOpenProbe (+ 1 Reserve)` | **`7` / `8`** *(`11` w/ daily+RR+M=2)* | `1 rl + 1 lease + 1 cred + 1 acct + 0..1 prov + 2 usage + 1 gw_req (+2 ledger)` | **`7–8` / `9–10`** *(`12` / `14` cold)* |
| **`N = 5` Multiple Account Isolation** (`4` closed `5xx` fails + `1` win, `M = 0`) | `6 Base + 4 * 2 (cred+acct batch + cond prov/alerts/usage batch) (+ 1 Reserve)` | **`14` / `15`** | `1 rl + 4*(1 cred + 1 acct + 2 usage) + 2 usage + 1 gw_req (+2 ledger)` | **`20` / `22`** *(warm)* |
| **`N = 5` All Accounts Failing / Exhausted** (`5` half-open outages, `M = 0`, daily+RR) | `8 Max Base + 5 * 3 (half-open lease + 2 fail batches) (+ 1 Reserve -> 24)` | **`23` / `24`** | `3 + 5*(1 lease + 1 cred + 1 acct + 1 prov + 2 alerts + 2 usage) + 1 gw_req (+2 ledger)` | **`44` / `46`** |
| **`N = 5` Worst-Case Circuit Open + Half-Open Win + `M = 2` Quotas + Guard** | `8 Max Base + 4 * 3 (4 half-open fails) + 1 (win lease) + 1 Reserve + 1 (quota batch)` | **`22` / `23`** | `3 + 4*(8 outage) + (1 lease + 3 cold touches + 3 recov + 2 usage + 1 gw_req) + 4 (quotas+alerts) + 2 ledger` | **`45` (`M=0`) / `49` (`M=2`) [off]<br>`47` (`M=0`) / `51` (`M=2`) [on]** |

**Explicit Defensible Budgets & Safety Margins (`DESIGNED` vs Official Cloudflare Limits):**
- **Metric A Budget (`D1 API Calls / Queries per Invocation`):** **`<= 25` D1 API calls** (proven max **`23`–`24`**, leaving a **`25`–`26`-query (`>= 50%`) margin** below Cloudflare Workers Free **`50` queries/invocation**; even summing `24 D1 + 5 upstream fetch + 1 KV <= 30 <= 50` Free Plan subrequests!).
- **Metric B Budget (`totalChanges` Logical Mutated Rows):** **`<= 45` (`M=0`) / `<= 49` (`M=2`)** with `d1_write_guard = false`, and **`<= 47` (`M=0`) / `<= 51` (`M=2`)** with `d1_write_guard = true` (`Reserve + Reconcile`); warm operational sub-bounds (`guard=off`): `4` (`N=1`), `20` (`N=5` isolated), `24` (`N=5` single outage).

### 5.5 Metric C Physical `rows_written` Upper Bound & D1 Write Guard Compatibility (`VERIFIED` + `DESIGNED` + `NOT EXECUTED`)

> **Phase 0 Reconciliation Note vs `857a37aa` (`d1-write-accounting.ts`, `write-budget.service.ts`, `0004_d1_write_budget.sql`):**
> `857a37aa` already replaced legacy `container.ts:120` (`gw*2 + att*4`) with `TrackedD1Database` + `computeGatewayWorstCaseReservation()` in `backend/src/utils/d1-write-accounting.ts`, where `TABLE_INDEX_SPECS.accounts` and `withAccountsInsertWritesPerRow` (`usage_events: 8`, `usage_daily: 5`, `credentials: 5`, `quota_snapshots: 4`) are already pre-defined behind `accountsSchemaActive?: boolean` (**currently `false`**; DO NOT enable in Phase 0).
> - **Committed Ledger Overhead (`0004_d1_write_budget.sql` vs Rev 6 `+2` Draft):** Because `857a37aa` uses `d1_write_reservations` leases instead of `res_b0`/`res_b1`, `d1-write-accounting.ts:290-291` charges `reserveCost = 6` + `reconcileCost = 3` (`9` ledger writes, plus `computeMaxHeartbeatWrites()` = `2 * (ceil(streamMaxDurationMs / intervalMs) + 1)`, e.g. `22` for 10 min @ 60s), yielding **`166`** non-streaming (`188` w/ 10-min SSE) for `N=5, M=2, stage < 75` when `accountsSchemaActive: true` (vs Rev 6's `161` under its `+2` model).
> - **Unresolved Accounting Uncertainties Flagged for Phase 2A (`NOT YET MODIFIED`):**
>   1. `d1-write-accounting.ts:318-322` calculates `winAttemptMax = 36` (`baseWin = 8+5+5 = 18`, `winExtras = 18`), which is **`2` writes lower** than Rev 6's `38` (`2 lease + 2 touches + 5 recoveries + 8 usage_events + 5 usage_daily + 8 quotas + 8 alerts`).
>   2. `N = 0` in `d1-write-accounting.ts:307` computes `10 + 6 + 3 = 19` (`10` app + `9` ledger) vs Rev 6's `12` (`10 + 2`).
>   3. `d1-write-accounting.ts:293-296` returns `15` at `stage >= 98` even when `isStreaming: true` (omits SSE heartbeat writes if `upgradeToStreaming` executes at `98%..99.5%`).
>   4. `TABLE_INDEX_SPECS` omits `model_account_eligibility` (`PK(model_id, account_id)` + `idx_mae_account` = `3` B-trees/row on admin/backup mutations & `ON DELETE CASCADE` cascades); `credentials` rebuild, 1:1 legacy `accounts` backfill (`6` B-trees/row), and `usage_daily` rebuild create a one-time migration write spike during `0005_accounts.sql`.
>   5. `gateway.routes.ts:42-47, 108-111` and `write-budget.service.ts:208-211` still use individual `settings.getNumber()` reads and opportunistic `recoverExpiredReservations(now, 5)` rather than §5.3's shared `settings.listAll()`, leaving final Metric A query count parity verification pending Phase 2A.

1. **Exact Pre-Guard Legacy Audit (`VERIFIED` in historical `67a99b8b` `backend/src/container.ts:105-136`):**
   - Exact frozen line `120`:
     ```ts
     const estWrites = gw.gatewayRequests * 2 + att.attempts * 4;
     ```
   - `container.ts:111-130` compares `estWrites >= dailyLimit * 0.9` against `plan.d1.rows_written_per_day` (`100_000` Free default) and sheds **only** `QuotaService.saveSnapshots` (`quota.service.ts:21-24`). Revision 5 previously proposed `gw*8 + att*14` (**`78` for `N=5`**), which **Revision 6 rejects** because `N=5` worst-case outages reach **`~159` physical writes** before ledger self-writes!

2. **Exact Physical B-Tree `rows_written` Across ALL Gateway, Admin & Cron Paths (`PRAGMA index_list` & VDBE `EXPLAIN` Checked; `workerd` Runtime `NOT EXECUTED`):**
   - **Per-Statement Table + PK Autoindex (`sqlite_autoindex_*`) + Affected Secondary Indexes:**
     - `usage_events` `INSERT`: `1 + 1 PK + 6 sec` = **`8`** (`7` frozen Phase 2)
     - `usage_daily` `INSERT / UPSERT`: `1 + 1 PK + 3 sec` = **`5` cold** (`3` frozen), **`1` warm** `DO UPDATE`
     - `gateway_requests` `INSERT`: `1 + 1 PK + 2 sec` = **`4`**
     - `credentials` `UPDATE`: **`1`** (`health_status`/`failures`/`last_used_at`), **`2`** (`cooldown_until` -> `idx_credentials_cooldown`), max `5` admin
     - `accounts` `UPDATE`: **`1`** (`last_used_at`), **`2`** (`circuit_open_until`/`half_open_probe_expires_at` -> `idx_accounts_circuit`), max `6` admin
     - `providers` `UPDATE`: **`1`** runtime health UPDATE (max `3`)
     - `alert_events` `INSERT`: `1 + 1 PK + 2 sec` = **`4`**
     - `quota_snapshots` `INSERT`: `1 + 1 PK + 2 sec` = **`4`** (`3` frozen)
     - `rate_limit_windows` `UPSERT`: **`3` cold / `1` warm** (`rowid` kept for `rate-limit.repository.ts:36`)
     - `rotation_state` `UPSERT`: **`2` cold / `1` warm**
     - `gateway_clients` `touchLastUsedThrottled`: **`1`** (`last_used_at` unindexed)
     - `d1_write_budget_daily`: **`2` cold first write of UTC day / `1` warm `UPDATE`** (each `Reserve` + `Reconcile` adds `1 + 1 = 2` warm, `3` cold first day)
   - **Complete Path Derivation & Proven Gateway Request Upper Bound ($W_{\max}(N)$):**
     - **Request Envelope ($W_{\text{req}}$):** warm `1 (rl) + 4 (gw_req) = 5`; cold worst-case `3 (gw:) + 3 (gw_daily:) + 2 (cold RR) + 1 (gateway_clients touch) + 4 (gw_req) =` **`13`** (`<= 10` when `N=0`, no client touch/RR: `3 + 3 + 4 = 10`).
     - **Per Failed Attempt ($W_{\text{fail}}$):** warm degraded `11`; half-open outage w/ `2` deduped alerts (`account_unavailable` + `provider_unavailable`) + cold `usage_daily`: `2 (lease) + 1 (cred) + 2 (acct) + 1 (prov) + 8 (2 alerts) + 8 (usage_events) + 5 (cold usage_daily) =` **`27`**. *(Any `401`/`429` attempt w/ half-open release + 1 alert + cold daily = `23 <= 27`; aborted pre-fetch race loss = `0` writes and not counted as an attempt.)*
     - **Winning Attempt ($W_{\text{win}}$, at most `1` per request):** warm healthy `8 + 1 = 9`; worst-case half-open recovery + cold `cred`/`acct` touches + `cooldown_until` + `acct` + `prov` recoveries + cold `usage_daily` + `M=2` `quota_snapshots` + `2` threshold alerts: `2 (lease) + 2 (cold cred/acct touches) + 5 (2 cred + 2 acct + 1 prov recovery) + 8 (usage_events) + 5 (cold usage_daily) + 8 (M=2 quotas) + 8 (2 quota alerts) =` **`38`**.
     - **Non-Gateway Paths (Excluded from Static Gateway Formula!):**
       - Partial `429` rejected after `gw:` passes & `gw_daily:` rejects (`rate-limit.service.ts:183-209`): `1–3` B-trees with **no** `gateway_requests` row!
       - Admin mutations + `/test` connection probes: `1–3` admin RL + `2–15+` resource edits + `4` `audit_events` (+ `0..8` quotas / `0..4` alerts on `/test`).
       - Midnight Cron (`cron.service.ts:88-110`): `deleteOldUsageEvents(..., 5000)` deletes up to `5,000 * 8 = 40,000` index+table rows (`+ gateway_requests` `5,000 * 4 = 20,000` = **`60,000+` `rows_written` in ONE `00:00 UTC` run!**).
     - **Guaranteed Per-Request Gateway Physical Upper Bound (`W_max(N)`, INCLUDING `Reserve + Reconcile = +2` ledger writes):**
       $$W_{\max}(N) = \begin{cases} 10 + 2 = \mathbf{12} & (N = 0 \text{ post-RL fail}) \\ 13 + 27(N - 1) + 38 + 2 = \mathbf{26 + 27 \cdot N} & (N \ge 1, M \le 2) \end{cases}$$
       *(Exact check: `N=1 -> 13 + 38 + 2 = 53`; `N=5, F=4, W=1 -> 13 + 108 + 38 + 2 = 161` [`159` app writes + `2` ledger writes]; `N=5, F=5 -> 13 + 135 + 2 = 150 <= 161`. First request of new UTC day adds `+1` PK autoindex on `d1_write_budget_daily`. Mathematical rejection of earlier formulas: `att*4` yields `6` `N=1` / `22` `N=5`, `att*5` yields `7` / `27`, Revision 5 `gw*8 + att*14` yields `22` / `78` — ALL THREE fail below `53` / `161` and even below warm `N=5` `58–62`! Note: ANY static offline estimate without D1 ledger tracking MUST be labeled a **heuristic** ONLY, not an upper bound.)*

3. **Persistent Daily Accounting Architecture (`DESIGNED` — `d1_write_budget_daily` Atomic Reserve -> Execute -> Reconcile):**
   - **Never relies on Worker memory:** `sum(result.meta?.rows_written ?? fallback)` is summed only for the duration of a single request and flushed durably to **`d1_write_budget_daily`** (`0` data loss on isolate eviction or deployment!).
   - **Concurrent Atomic Reservation (`Reserve`):** Before dispatching Attempt `1`, calculate request window `reqWin = Math.floor(now / 120_000)` (`slot = reqWin % 2`) and `reserveBudgetDate = utcDateString(now)`. Pick `R_req` bounded by active stage (`<= W_max(N_effective)`):
     - In ONE atomic SQL statement (`INSERT INTO d1_write_budget_daily ... ON CONFLICT DO UPDATE ... RETURNING`), D1 adds `R_req` to `res_b{slot}` (resetting stale crashed leftovers whenever `res_b{slot}_window <= reqWin - 2`, i.e., `>= 2–4` minutes old!), computes `effectiveUsed = observed_writes + (res_b0_window >= reqWin - 1 ? res_b0 : 0) + (res_b1_window >= reqWin - 1 ? res_b1 : 0)`, AND atomically advances `highest_stage_alert` (`0 -> 75 -> 85 -> 95`) so **at most ONE concurrent Worker** across the entire fleet receives `emitStageAlert = 75 | 85 | 95`.
   - **Anti-Double-Count Reconciliation (`finally Reconcile`):** In a `finally` block (executing for `200`, `4xx`/`5xx`, upstream timeout, partial retries, OR pre-attempt failure!), compute `actualRequestWrites = (reserveMetaRowsWritten ?? (inserted ? 2 : 1)) + sum(attemptAndOutcomeMetaRowsWritten) + 1` *(where `+1` accounts deterministically for `Reconcile`'s own `UPDATE`!)*. Fold `Reconcile` into the existing final `db.batch()` (or standalone `UPDATE` on early abort/stream close) targeting the **exact `reserveBudgetDate`** (`23:59:59Z -> 00:00:02Z` straddle safety!):
     - Subtract `R_req` from `res_b{slot}` (guarded `AND res_b{slot}_window = ?reqWin` so an expired >4m slot never underflows the newer window!) AND `observed_writes = observed_writes + ?actualRequestWrites`.
     - **When `result.meta.rows_written` is unavailable** (e.g., Node/Vitest local mock returning `0` or omitted): accumulate `estimated_writes = estimated_writes + deterministicFallbackPhysicalWrites` alongside `observed_writes`, and guard compares `Math.max(observed_writes, estimated_writes) + effective_reserved`.
   - **Non-Gateway & Midnight Cron Integration:**
     - Admin writes, `/test` probes, and partial `429` RL (`gw:` succeeded before `gw_daily:` rejected) increment `observed_writes += actualMetaOrFallback + 1` in D1.
     - `CronService` checks `d1_write_budget_daily` before midnight retention (`utcHour === 0`): deletes are chunked strictly so total deletion writes per midnight run stay **`<= 10%` of `plan.d1.rows_written_per_day`** (`<= 1,250` `usage_events` rows = `<= 10,000` writes), skipped completely above `>= 75%`!
   - **Explicit Storage Limitations:** Adds `+2` B-tree writes per guarded gateway request (skipped when `d1_write_guard_enabled = false`); `120s` bucket auto-expiry clears rare hard isolate kills after `2–4` minutes (temporarily conservative over-reservation `<= R_req` during those `2–4` minutes); multi-minute SSE streams >4 min see bucket expiration clamp safely (`0` underflow) before `observed_writes` absorbs final write count.

4. **Concurrency & Graduated Threshold Safety (`75% / 85% / 95% / 98% / 99.5%` — `DESIGNED`):**
   Because `Reserve` serializes on the single `utc_date` row **before** attempts run, concurrent requests **cannot** simultaneously pass `75%`, `85%`, `95%`, `98%`, or `99.5%`:
   - **`>= 75%` (`75,000` Free):** `highest_stage_alert` allows **`<= 1` `warning` alert/day (`+4` writes max)**; sheds `quota_snapshots` & optional `last_used_at` touches (`R_req` drops by `-18`).
   - **`>= 85%` (`85,000` Free):** **`<= 1` `critical` alert/day**; pauses cron analytics writes + **clamps `effectiveMaxTotalAttempts = Math.min(policy.max_total_attempts, 2)`**, eliminating `5x` retry amplification (`R_req` drops to `<= 26 + 27*2 = 80`).
   - **`>= 95%` (`95,000` Free):** **`<= 1` `emergency` alert/day**; enables **Aggregate-Only Safety Mode + `effectiveMaxTotalAttempts = 1`** — keeps `usage_daily` (`1–5`), `rate_limit_windows` (`1–3`), and `audit_events` intact while shedding granular `usage_events` (`-8`/attempt) and non-error `gateway_requests` (`-4`/req). Physical writes fall to **`3–4` B-trees/req** (`R_req <= 10`).
   - **`>= 98%` (`98,000` Free — Pre-Exhaustion Headroom = `2,000` writes):** **Zero guard alert D1 writes (`safeLog('error', ...)` only)**, zero cron deletes, zero non-critical writes (`only RL + ledger = 2 B-trees/req` -> reserves `<= 2`). Prevents guard alerts/retries from self-exhausting the final `2,000` writes.
   - **`>= 99.5%` (`99,500` Free — Hard Stop):** Rejects new gateway executions **before rate-limit or routing writes** with `503 d1_daily_write_budget_exhausted` (`0` D1 writes!) + `safeLog('error')`, preserving the remaining `500` writes for owner admin inspection, kill-switch updates, or recovery.

### 5.6 Cloudflare GraphQL Analytics Dependency Rules (`DESIGNED`)
Cloudflare GraphQL Analytics (`d1AnalyticsAdaptiveGroups`, `workersInvocationsAdaptive`) is strictly an **observed eventual-consistency signal**, NEVER a primary real-time guard:
1. **Unavailable (`CF_ANALYTICS_TOKEN` / `CF_ACCOUNT_ID` / `CF_D1_DATABASE_ID` missing or network failure):** `d1_rows_written` returns `status: 'unavailable'`, `value: null`; guard operates 100% from `d1_write_budget_daily` without blocking requests.
2. **Missing Data (`errors[]` or empty result):** Preserve prior `hosting_metrics` row (never fabricate `0`), skip update, log reason.
3. **Stale Data (`now - observed_at > 7,200,000ms` / `local_stale_after_seconds`):** Marked `status: 'stale'`; ignored by `AlertsService.evaluatePercentageThreshold()` (`alerts.service.ts:64`) AND **ignored by `d1_write_guard`** (relies strictly on `d1_write_budget_daily`).
4. **Delayed Data (Eventual Analytics Lag & UTC Midnight Boundary Skew):** Each CF Analytics datapoint stores `period_start = dayWindowStart(now)` (`utc_date`). Even when fresh (`!stale`) AND matching current `utc_date`, analytics lag means it serves only as a monotonic observed floor (`Math.max(localUsed, cfDbRowsWritten)`) for **RelayNest's `databaseId`** without mutating `d1_write_budget_daily` counters blindly.
5. **Auth Failure (`HTTP 401/403`):** Sanitized `safeLog` warning + `1` deduped `cloudflare_analytics_auth_failed` warning alert; gateway traffic & `d1_write_budget_daily` continue uninterrupted.
6. **Scope Separation:** Separate `hosting_metrics` rows / DTO fields track `relaynest_db_rows_written` (`databaseId` filter) vs `account_d1_rows_written` (unfiltered account scope) explicitly.

### 5.7 Explicit Cloudflare Account-Wide Free-Tier Limitation (`VERIFIED` Limit Rule / Architectural Boundary)
Cloudflare Workers Free applies **`100,000 rows_written/day`** (`5,000,000 rows_read/day`) **across the entire Cloudflare account**:
- **A. RelayNest Database Usage:** Measured, reserved, and bounded (`Reserve -> Reconcile` + `W_max` + graduated `75%/85%/95%/98%/99.5%` protection) by RelayNest.
- **B. Other D1 Databases / External Apps in the Same Cloudflare Account:** Completely invisible in real time to RelayNest's `D1Database` binding (`Reserve` cannot observe or throttle writes from sibling Workers, other apps, or manual Wrangler CLI queries).
- **C. Total Account-Level Consumption (`A + B`):** Enforced globally by Cloudflare.
- **Explicit Honesty Guarantee:** **RelayNest CANNOT guarantee staying below Cloudflare's account-wide `100,000 rows_written/day` Free limit when other D1 databases, external Workers, or manual D1 scripts share the same Cloudflare account.** Full operational isolation requires dedicating a Cloudflare account to RelayNest (or upgrading to Workers Paid); otherwise, `d1_write_guard` provides best-effort protection for RelayNest's own D1 database (`A`) only. *(Exact runtime behavior & `meta.rows_written` remain **`NOT EXECUTED`** until Phase E CI.)*

---

## 6. Transaction-Safe Account Deletion & Model Eligibility (`Designed`)

Revision 2 relied on JS pre-flight queries prior to `db.batch()`, leaving a TOCTOU window if `PATCH /models/:id` or `INSERT INTO credentials` committed between pre-flight and `db.batch()`. Revision 3 eliminates check-then-write trust via **three layered D1/SQLite transaction guarantees** executed atomically inside ONE `await db.batch([...])`:

1. **Foreign-Key Locks (`ON DELETE RESTRICT` + Composite Provider FK):**
   `DELETE FROM accounts` is blocked atomically inside `db.batch()` if ANY credential (even one inserted concurrently milliseconds earlier!) references `source.id`, rolling back the entire batch (`SQLITE_CONSTRAINT_FOREIGNKEY` -> HTTP `409`).
2. **Schema Triggers Enforcing `selected_accounts` & Same-Provider Invariants (`Section 2.3`):**
   - When `DELETE /accounts/:id` deletes `source`, `ON DELETE CASCADE` deletes `model_account_eligibility` rows inside the **same `db.batch()` transaction**; if a concurrent request concurrently removed sibling `Acct B` from `M1` OR flipped `M1` from `'all_accounts'` to `'selected_accounts'` with `[Acct A]`, trigger **`trg_mae_no_empty_del`** immediately calls `RAISE(ABORT, 'selected_accounts_empty_eligibility')` -> rolls back the **entire `db.batch()`** (leaving `credentials`, `models`, `mae`, and `accounts` completely untouched!) and returns **`409 conflict`** — **even when `confirm_last_account=true` is set!**
   - Similarly, updating `M1` (`PATCH /models/:id` or `PUT /models/:id/eligible-accounts`) executes in trigger-safe order inside one `db.batch()`:
     1. When changing to `selected_accounts` (or modifying accounts): `INSERT OR IGNORE INTO model_account_eligibility ...` new IDs **FIRST** (checking same-provider trigger + valid account FK inside SQL!),
     2. Then `DELETE FROM model_account_eligibility WHERE model_id = ? AND account_id NOT IN (...)` (zero intermediate moment with `0` rows!),
     3. Then `UPDATE models SET eligibility_mode = 'selected_accounts' ...` (`trg_models_selected_nonempty_upd` guarantees `>= 1` row!).
     4. When changing to `'all_accounts'`: `UPDATE models SET eligibility_mode = 'all_accounts'` **FIRST**, then `DELETE FROM model_account_eligibility WHERE model_id = ?`.
3. **Conditional In-Batch Reassignment, Eligibility Transfer & Last-Account Atomic Guard:**
   Inside `DELETE /admin/v1/accounts/:id` `db.batch()`:
   - Target existence & same-provider check enforced **inside** SQL statements (`WHERE account_id = ?source AND EXISTS (SELECT 1 FROM accounts t WHERE t.id = ?target AND t.provider_id = ?sourceProvider)`).
   - If `transfer_model_eligibility=true`: `INSERT OR IGNORE INTO model_account_eligibility` executes inside the **same `db.batch()`** before deleting `source`, capturing even concurrently added model mappings referencing `source`.
   - If `confirm_last_account !== true`: trailing batch assertion statement `SELECT CASE WHEN (EXISTS(SELECT 1 FROM providers p WHERE p.id = ?providerId AND p.enabled = 1) AND NOT EXISTS(SELECT 1 FROM accounts a WHERE a.provider_id = ?providerId) AND EXISTS(SELECT 1 FROM models m WHERE m.provider_id = ?providerId AND m.enabled = 1)) THEN json('{last_account_on_active_provider') ELSE '{}' END` aborts the entire `db.batch()` transaction if a concurrent request created an enabled model on that provider while deleting its last Account! *(Core SQLite trigger + `json()` atomic batch rollback behavior was tested in `:memory:` `node:sqlite`; full Worker/endpoint integration stays `Acceptance criteria defined` until Phase B/D.)*

---

## 7. Account-First Fairness Across Multi-Model Fallback Groups (`Designed`)

Revision 2 grouped routing slots by `(member.provider_id, member.model_row_id, account.id)`, which gave an Account hosting `2` Models in the same fallback group `2x` routing weight against a sibling Account hosting `1` Model. Revision 3 fixes this cleanly:

### 7.1 Fairness Scope = `1` Account Slot Per Unique `account.id` Within `modelTarget`
- In `POST /v1/chat/completions`, the routing target `modelTarget` is a **Fallback Group** (`public_id`, e.g., `'fast-free'`) or **`'auto'`**.
- After filtering configured usable paths + live non-open/non-leased/non-cooled `(member, account, credential)` tuples (and deduplicating `'auto'` by `(provider_id, upstream_model_id, account.id, credential.id)`), **group ALL surviving tuples by `account.id` (`1` Slot per unique `account.id`)**!
- An Account NEVER gains duplicate routing slots inside `modelTarget` from holding multiple Credentials **OR** from hosting multiple Models in the same fallback group!

### 7.2 Tiered Account -> Model -> Credential Ordering & Wave Emission
1. **Tier 1 — Sort Distinct Account Slots (`account.id`):**
   - **Canonical Tie-Breaker:** `provider.priority ASC` -> `account.priority ASC` -> `account.id ASC`.
   - **`priority`:** `provider.priority ASC` -> `account.priority ASC` -> `account.last_used_at ASC (NULLS FIRST)` -> `account.id ASC`.
   - **`least_recently_used`:** `account.last_used_at ASC (NULLS FIRST)` -> Canonical Tie-Breaker.
   - **`least_observed_usage`:** `todayAccountUsage(account.id) ASC` (`SUM` from `usage_daily`) -> `account.last_used_at ASC (NULLS FIRST)` -> Canonical Tie-Breaker.
   - **`round_robin`:** Sort unique `account.id` slots by Canonical Tie-Breaker; if `slots.length > 1`, call `index = routingRepo.nextRoundRobinIndex('rr:' + modelTarget, now)` and rotate the **`Account[]` array** by `(index - 1) % slots.length`. Every Account gets exact **`1 / K`** primary selection probability!
2. **Tier 2 — Order Models & Credentials Within Each Selected Account:**
   - Within Account `A`, order compatible Models deterministically (`member.model_row_id ASC`) and Credentials by `todayCredUsage(c.id) ASC` (if `least_observed_usage`) else `c.last_used_at ASC (NULLS FIRST)` -> `c.id ASC`.
   - Build Account `A`'s ordered fallback sequence with **Credential diversity first, then alternate Models**: emit primary Model across distinct Credentials `[(m0, c0), (m0, c1), ...]`, followed by secondary Models `[(m1, c0), ...]` so a rate-limited/invalid Credential rotates keys before retrying another Model with the same broken key.
   - **Explicit Documented Limitation:** Model-selection fairness inside a single multi-model Account is deterministic (`model_row_id ASC`), not round-robin across models of the same Account — avoiding an extra `rotation_state` D1 write per request while guaranteeing true Account-level fairness across the fallback group!
3. **Tier 3 — Wave Emission Across Ordered Accounts:**
   - **Round `0`:** emit `1` primary `(m0, c0)` from EVERY Account in `orderedAccounts` **first**!
   - **Round `r >= 1`:** emit `r`-th intra-account entry per Account sequentially!
   - Guarantees Account B receives its turn BEFORE Account A's extra credentials or extra models consume retry attempts!

### 7.3 Worked Examples (All 4 Required Topologies)
1. **1 Account (`A`) + 3 Credentials (`c1, c2, c3`), `max_per_provider_attempts = 3`:** `orderedAccounts = [A]` -> Wave 0 `(m1, c1)` -> Wave 1 `(m1, c2)` -> Wave 2 `(m1, c3)`. (`Default = 1` tries only `c1`.)
2. **2 Accounts (`A` w/ 3 keys, `B` w/ 1 key) under 1 Provider `P1`:** `slots = [A, B]` (`2` slots, NOT `4`!). Under `round_robin`, Req 1 tries `A` then `B`; Req 2 tries `B` then `A` (exact **50/50**).
3. **1 Account (`A`) w/ 2 Models (`m1, m2`) in group `'fast-free'` + 1 sibling Account (`B`) w/ 1 Model (`m3`):** `slots = [A, B]` (`2` slots, NOT `3`!). `round_robin` alternates `A -> B -> A -> B` (**50/50**, never 2/3 bias toward `A`!). On Attempt 1 fail on `A (m1, c1)`, Attempt 2 tries `B (m3, B_c1)` before falling back to `A (m2, c1)`.
4. **3 Accounts Across 2 Providers Sharing `'fast-free'` (`P1: A [m1,m2], B [m1]`; `P2: C [m4]`):** `slots = [A, B, C]`. `round_robin` rotates `[A, B, C] -> [B, C, A] -> [C, A, B]` (**33.3% each**). Preserves `max_per_provider_attempts` (`1..5`, default `1`), `max_total_attempts` (`1..5`), no retry after first SSE byte, and overall `deadlineMs` bounds.

---

## 8. Admin API Contract, Backward Compatibility & Backup `v1`/`v2` (`Designed`)

### 8.1 Account & Backward-Compatible Endpoints (`/admin/v1/...`, `Bearer rna_...`)
- **`GET /admin/v1/accounts` & `GET /admin/v1/providers/:providerId/accounts`:** Ordered `priority ASC, label ASC, id ASC`; includes `credential_count`, `enabled_credential_count`, `usable_credential_count`, `invalid_credential_count`, `cooldown_credential_count`, `effective_availability`, `circuit_open_until`, `half_open_probe_expires_at` (`half_open_probe_token` stays internal).
- **`GET /admin/v1/accounts/:id`:** Account DTO + `credentials: MaskedCredentialDto[]` + `eligible_model_ids: string[]`.
- **`POST /admin/v1/providers/:providerId/accounts` & `PATCH /admin/v1/accounts/:id`:** Zod `.strict()`; enforces unique `(provider_id, lower(label))` (`409 conflict`); `reset_health: true` clears `health_status = 'unknown'`, `circuit_open_until = NULL`, `half_open_probe_token = NULL`, `half_open_probe_expires_at = NULL`, `consecutive_failures = 0`, `last_failure_at = NULL`, `last_error_code = NULL`.
- **`DELETE /admin/v1/accounts/:id`:** Transaction-safe deletion (`Section 6`) supporting `?reassign_to_account_id=`, `?transfer_model_eligibility=true|false`, `?on_empty_model_eligibility=switch_to_all_accounts|disable_models`, `?confirm_last_account=true|false`.
- **`GET/POST /admin/v1/accounts/:accountId/credentials` & Backward Compat on `/providers/:providerId/credentials`:** Legacy callers omitting `account_id` auto-create `'Default account'` (`0` accounts) or bind to the sole Account (`1` account), rejecting `>= 2` accounts (`422`). `PATCH /credentials/:id` adds optional `account_id` (same-provider only, `422` on mismatch, emits `credential.reassign` audit & busts KV). `MaskedCredentialDto` adds `account_id`.
- **`GET /admin/v1/dashboard`:** Adds `accounts: AccountDto[]` cleanly while keeping existing Stage 0–4 keys intact.
- **`GET /admin/v1/usage/summary` & `/usage/events` & `/quotas`:** Adds `group_by=account` (preserving `NULL` legacy rows as `attribution_status: 'legacy_unattributed'`), nullable `account_id` on new `usage_events`, and `account_id` + `captured_account_id` on `quotas`.

### 8.2 Backup `v1` & `v2` Export / Import Semantics
- **Export (`GET /admin/v1/backup/export`, `schema_version: 2`):** Exports `providers[]`, `accounts[]` (`id, provider_id, label, owner_note, priority, enabled`), `fallback_groups[]`, `models[]` (`eligibility_mode`), `model_account_eligibility[]`, `routing_policy`, `settings`, `gateway_client_labels[]`. **Never exports `credentials`, `encrypted_secret`, `key_fingerprint`, or `key_hash`.**
- **Explicit Non-Secret Restore Limitation:** Deleting/rebuilding on a clean D1 database restores zero `credentials` rows and zero `rn_` keys; restored models stay unroutable and omitted from `/v1/models` until the owner re-adds provider credentials under Accounts and creates new `rn_` keys. On an already populated D1 database, existing DB credentials stay linked to their existing `account_id` rows (matching `id` and `provider_id`), and deleted credentials or past `credential -> account` bindings cannot be restored from a non-secret backup. `POST /admin/v1/backup/import` returns `credential_restore_supported: false` and explicit `warnings[]`.

| Concern | `schema_version: 1` (Legacy Import) | `schema_version: 2` (Account-Aware Import) |
|---|---|---|
| **In-Payload Duplicate Conflicts (`409`)** | Duplicate provider ID/name, group ID/public ID, model composite key. | Same **plus** duplicate `account.id`, `accounts(provider_id, lower(label))`, or `mae(model_id, account_id)`. |
| **Existing DB Conflicts Pre-Checked (`409`)** | Rejects provider name collision against another existing DB provider `id`. Preserves existing DB `accounts` / `credentials` / `mae`. | Same **plus** for every `acct_in`: (a) existing DB `account` with `id === acct_in.id && provider_id !== acct_in.provider_id` -> **`409 account_provider_mismatch`**; (b) existing DB `account` with `id !== acct_in.id && provider_id === acct_in.provider_id && lower(label) === lower(acct_in.label)` -> **`409 account_label_conflict`**. |
| **Referential Integrity & Cross-Provider (`422`)** | Validates URLs, headers, group floor, `generic_http` mapping, settings, `403` allowlist gate. | Same **plus** `account.provider_id` must resolve; `mae` `model_id` & `account_id` must resolve **and** share the exact same `provider_id`; zero `selected_accounts` models may end up with `0` eligible accounts. |
| **Model Eligibility Merge / Replace** | Existing DB models keep current `eligibility_mode` & `mae`; new models default to `'all_accounts'`. | Deterministic per-included-model replace using trigger-safe insert-before-prune (`INSERT` imported pairs -> `DELETE` stale pairs -> `UPDATE eligibility_mode`) inside one `db.batch()`. Unmentioned DB models retain existing rows. |
| **Transaction & Cache Invalidation** | Single atomic `await this.db.batch(statements)` rollback on any error + `invalidatePublicModelsCache(this.env.KV)` on live commit. | Single atomic `await this.db.batch(statements)` rollback + triggers protecting invariants + `invalidatePublicModelsCache(this.env.KV)` on live (`dry_run=false`) commit. |

---

## 9. Strict 9-Case Connection Test Behavior (`Designed`)

Applies across `POST /admin/v1/providers/:id/test`, `POST /admin/v1/accounts/:id/test`, and `POST /admin/v1/credentials/:id/test`. **Invariant:** Only the single explicitly resolved `(targetAccount, targetCredential)` may be tested/updated; never loops across Accounts or alters unrelated Accounts/Credentials.

| # | Input / Condition | Validation & Selection Rule | Status & Side-Effect Guarantee |
|---|---|---|---|
| **1** | **`account_id` only** (`POST /providers/:id/test { account_id }` or `POST /accounts/:id/test`) | Verify `account` exists (`404`), belongs to provider (`422`), `enabled === 1` (#5); pick first enabled credential under `account.id` (`ORDER BY (health_status != 'invalid') DESC, last_used_at ASC, id ASC`). | Tests ONLY that 1 `(account, cred)`. |
| **2** | **`credential_id` only** (`POST /providers/:id/test { credential_id }`) | Verify `cred` exists (`404`), belongs to provider (`422`), load parent `account`, check both enabled (#5, #6). | Tests ONLY `(cred.account_id, cred.id)`. |
| **3** | **Both `account_id` & `credential_id`** | Verify both belong to provider (`422`), **`cred.account_id === account.id`** (#8), both enabled (#5, #6). | Tests ONLY `(account_id, credential_id)`. |
| **4** | **Neither `account_id` nor `credential_id`** (`POST /providers/:id/test` empty body) | Pick 1st `enabled = 1` Account (`priority ASC, id ASC`) having `>= 1` `enabled = 1` Credential (never picking disabled accounts/creds). | Tests 1 pair; `400 invalid_request` if none. |
| **5** | **Disabled Account (`account.enabled === 0`)** | Explicit target or credential belonging to disabled Account. | **Reject `422 validation_failed`** (`0` network, `0` DB mutations). |
| **6** | **Disabled Credential (`credential.enabled === 0`)** | Explicit disabled `credential_id` -> `422 validation_failed`; Account holding only disabled creds -> `400 invalid_request`. | **`0` network, `0` DB health/alert mutations.** |
| **7** | **Account Without Credentials** | Target Account has `0` credentials. | **Reject `400 invalid_request`** (no fallback to sibling Accounts; `0` mutations). |
| **8** | **Credential Belonging to Different Account** | `cred.account_id !== targetAccountId`. | **Reject `422 validation_failed`** (`0` network, `0` mutations). |
| **9** | **`generic_http` Adapter** | Checked BEFORE dispatch on `/providers/:id/test`, `/accounts/:id/test`, and `/credentials/:id/test`. | Returns **`200 { ok: false, unsupported: true, latency_ms: 0 }`** with **`0` health mutations & `0` alerts**. |

- **Live Test Result Mapping (Active Non-`generic_http` Only):** `ok: true` clears target `cred` + target `account` health (`resetHealthOnSuccess`), saves `quota_snapshots` tagged `account_id`, resets recovering Provider if needed, and invalidates KV cache if `cred` recovered from `'invalid'`. `ok: false` classifies cleanly: `401/403` -> target `cred` `'invalid'` + alert + KV bust (Account untouched); `429` -> target `cred` `'cooldown'`; `5xx`/timeout -> target `cred` & target `account` `'degraded'` (sibling Accounts/Provider untouched).

---

## 10. Exact Migration Execution Order, Triggers & Rollback Strategy (`0005_accounts.sql` — `DESIGN ONLY`, Not Created)

*(Renumbered from `0004_accounts.sql` -> **`0005_accounts.sql`** because `0004_d1_write_budget.sql` occupies slot `0004` in `HAVENORA1/RelayNest` `857a37aa`.)*

1. Create `accounts` table (incl. `half_open_probe_token`, `half_open_probe_expires_at`) + `ux_accounts_provider_label` + `ux_accounts_id_provider` + `idx_accounts_provider_enabled` + `idx_accounts_circuit` under `PRAGMA foreign_keys = ON`.
2. Backfill `1` synthetic legacy Account per existing `credentials` row (`acct_leg_<credId>`, `ROW_NUMBER()` label `<= 69` chars, `WHERE NOT EXISTS`).
3. Create `credentials_new` (`ON DELETE RESTRICT` + composite `(account_id, provider_id)` FK), copy rows byte-for-byte, `DROP TABLE credentials; ALTER TABLE credentials_new RENAME TO credentials;`, recreate indexes.
4. `ALTER TABLE models ADD COLUMN eligibility_mode ...`; create `model_account_eligibility`; install invariant triggers (`trg_mae_same_provider_ins/upd`, `trg_models_selected_nonempty_ins/upd`, `trg_mae_no_empty_del`).
5. `ALTER TABLE usage_events ADD COLUMN account_id`; `ALTER TABLE quota_snapshots ADD COLUMN account_id`; rebuild `usage_daily` (`account_id = NULL`, `account_bucket = '__legacy_unknown__'`). *(Do **not** create or modify `d1_write_budget_daily` / `d1_write_reservations` — already created by committed `0004_d1_write_budget.sql`.)*
6. Rebuild `routing_policies` (`CHECK (max_per_provider_attempts BETWEEN 1 AND 5)`, preserving existing values/default `1`).
7. Update `settings` (`backup.schema_version` -> `'2'` where `'1'`).
8. **`ProvidersRepository.deleteWithChildren` Required Order (`providers.repository.ts:266`):**
   `DELETE FROM models WHERE provider_id = ?` (cascades `mae` cleanly after model row disappears!) -> `DELETE FROM credentials WHERE provider_id = ?` -> `DELETE FROM accounts WHERE provider_id = ?` -> `DELETE FROM providers WHERE id = ?`. *(Usage & quota history stays untouched.)*
- **Rollback Plan:** Prior to live D1 deploy (`wrangler.toml` unprovisioned), staging D1 (`relaynest-db-staging`) validates migration first; live production rollout captures a pre-migration D1 Time Travel bookmark before running `wrangler d1 migrations apply`.

---

## 11. Phase Execution Plan, Flutter Scope & Test Acceptance Criteria (`Acceptance criteria defined — NOT YET EXECUTED / NOT VERIFIED`)

*(Pre-Stage-5 Flutter UI scope (`Phase G`, `HAVENORA1/Tikala`): `AccountRecord` + credential rollup badges, `ProviderDetailsScreen` Account list & explicit test picker, `AccountFormScreen`, `AccountDetailsScreen` w/ guarded `Delete Account` reassign/eligibility options & disabled `generic_http` / empty / disabled guards, `CredentialFormScreen`/`Details` Account binding/reassign; zero Stage 5 Groups/Models/Routing/Usage/Settings UI.)*

| Phase | Target | Mandatory Test Acceptance Criteria *(Defined for Execution — Not Yet Run)* |
|---|---|---|
| **B** | `0005_accounts.sql`, `AccountsRepo`, `AccountService`, routes, `deleteWithChildren` | Populated `0001..0004` upgrade test (`PRAGMA foreign_key_check === 0`, 1:1 legacy accounts incl. duplicate labels, untouched ciphertexts + `decryptCredential` pass, `NULL` historical usage intact, `ON DELETE RESTRICT` blocks raw delete, `deleteWithChildren` passes, `max_per_provider_attempts` default `1` & `1..5` enforced, `0004_d1_write_budget.sql` tables preserved). |
| **C** | `RoutingService`, `FallbackService`, `ExecutionService` | Half-open probe concurrency race test (2 concurrent Workers -> 1 acquires `probeToken`, 2nd skips cleanly; crashed lease recovers after `half_open_probe_expires_at`; stale token cannot clear newer state; `2x` cooldown on `5xx`; lease release on `401`/`429`); multi-account outage test (`429`/disabled/empty/`invalid` never open Provider; `A`+`B`+`C` opening opens Provider immediately); `listPublicModels` & KV invalidation tests; `round_robin` fairness tests across all 4 topologies (`3`-key Account `A` vs `1`-key `B`; `2`-model `A` vs `1`-model `B` = **50/50**). |
| **D** | `model_account_eligibility`, Connection Tests, Concurrent Delete Tests | Trigger + batch concurrency tests (concurrent `DELETE /accounts/:id` vs `PATCH /models/:id` adding `selected_accounts` or removing sibling Account rolls back atomically -> `409`; concurrent `ADD` credential rolls back via `ON DELETE RESTRICT`; concurrent `ADD` enabled model rolls back via `confirm_last_account` batch guard); empty/`cross-provider` `422` tests; all 9 connection-test cases (`generic_http` 0 mutations). |
| **E** | `UsageRepo`, `QuotaService`, `Dashboard`, Budget & Batching Tests | Mid-day move `SUM` + `GROUP BY` test; `account_id = NULL` `legacy_unattributed` check; revised `rate-limit-and-budget.test.ts` verifying **Metric A (`D1 API calls`)** across `N=0` (`<= 7`), `N=1` (`<= 10`), `N=5` worst-case w/ quotas & outage (`<= 24`, budget `<= 25` vs Cloudflare `50` Free limit) and **Metric B (`totalChanges`)** (`guard=off`: `<= 45` `M=0` / `<= 49` `M=2`, warm `2/4/20/24`; `guard=on`: `<= 47` `M=0` / `<= 51` `M=2`); **Metric C & `d1_write_budget_daily` (`NOT EXECUTED` -> mandatory Phase E `Node` + `workerd` tests):** assert actual D1 `result.meta.rows_written` & `meta.rows_read` per statement and `N=0/1/5` flows, verify `W_max(N)` (`12` / `26 + 27*N`), test concurrent threshold reservation racing (`75%/85%/95%/98%/99.5%`), `highest_stage_alert` single-Worker CAS (`<= 1` alert/stage/day), `120s` crashed-reservation bucket expiry, UTC midnight straddle `reserveBudgetDate` attribution, zero double-counting of counter self-writes, midnight cron `<= 10%` retention chunking, and degraded/stale/`401` Cloudflare Analytics fallback + separate `databaseId` vs account-wide hosting fields. |
| **F** | `BackupService` (`v1` & `v2`) | `v1` & `v2` import/export tests, DB label/provider conflict pre-checks (`409`), insert-before-prune eligibility replacement + trigger protection, KV invalidation, `credential_restore_supported: false`. |
| **G–H** | Flutter `HAVENORA1/Tikala` Account UI + Full CI | `Provider -> Account -> Credential` UI + 9-case test guards, `pnpm typecheck`, `pnpm test`, `pnpm test:workers`, `flutter analyze --fatal-infos`, `flutter test`, `flutter build apk --debug`, updated manifests & Review ZIP. |
