# RelayNest Phase 1B — Dedicated GitHub Actions Staging Verification Workflow Design & Safety Review

- **Date:** 2026-12-11
- **Mode:** **DESIGN AND REVIEW ONLY** (Zero workflow executions, zero Worker deploys, zero D1/KV/secret mutations, zero runtime/migration/Flutter edits)
- **Authoritative Backend Baseline:** `HAVENORA1/RelayNest` `main` @ `05890f7f34627d567445b689896aa5eb5e1e4243` (merge of `9ee97ae00f7da6a6565ee96cb765abd502d3b3f0`, CI Run `48766112247` PASS)
- **Design Deliverables:**
  - Dedicated Workflow Draft (uncommitted/unexecuted): `.github/workflows/phase1b-staging-verify.yml`
  - This Design & Safety Review Document: `PHASE_1B_STAGING_WORKFLOW_DESIGN_REVIEW.md`

---

## 1. Workflow Architecture

| Architectural Element | Classification | Design Specification & Safety Controls |
|---|---|---|
| Dedicated Workflow File | **`DESIGNED`** | `.github/workflows/phase1b-staging-verify.yml` — isolated from existing `.github/workflows/staging-verify.yml` (which remains untouched pending separate review). |
| Trigger Model (`workflow_dispatch`) | **`DESIGNED`** | Manual `workflow_dispatch` only (never triggered automatically on `push` or `pull_request`), with safe defaults: `mode = 'read_only_preflight'`, `confirm_staging_deploy = 'PREVIEW_ONLY'`, `approved_sha = '05890f7f34627d567445b689896aa5eb5e1e4243'`, `enable_disposable_provider_keys = false`, `enable_analytics_refresh_test = false`. |
| Concurrency & Permissions | **`DESIGNED`** | `concurrency: { group: relaynest-phase1b-staging, cancel-in-progress: false }` prevents overlapping staging runs from racing on `relaynest-db-staging` or colliding on `RATE_LIMITER`; `permissions: { contents: read }` enforces least privilege. |
| Separation of Read-Only vs Mutating Jobs | **`DESIGNED`** | `job_a_read_only_preflight` executes zero writes and runs without staging environment mutations; `job_b` through `job_f` require `mode == 'full_staging_verify'`, exact `confirm_staging_deploy == 'CONFIRM_STAGING_ONLY'`, exact `approved_sha == '05890f7f34627d567445b689896aa5eb5e1e4243'`, and GitHub `environment: staging` approval. |
| Static Repo Baseline vs Staging Config | **`VERIFIED`** | `backend/wrangler.toml` (`[env.staging]`) defines isolated Worker `relaynest-staging`, D1 `relaynest-db-staging` (`fa9d6e73-3dd8-401d-84df-969e2a84912e`), KV `da6b62e6f1d946bd95a5526730ad1541`, and `RATE_LIMITER` (`limit = 5, period = 10`). Legacy `staging-verify.yml` was verified unmodified. |
| GitHub Context Safety (`jobs.<id>.if`) | **`VERIFIED` / `DESIGNED`** | `job_b_deploy_staging.if` checks literal `'05890f7f34627d567445b689896aa5eb5e1e4243'` (avoiding top-level `env.*` in `job.if`, which GitHub Actions rejects at workflow validation time) and multi-line heredoc delimiter `<<EOF_SETTINGS` for `GITHUB_OUTPUT`. |
| Runtime Stub Fail-Closed Guard | **`DESIGNED`** | While in Design-Only Review, Jobs `C`, `D`, and `E` intentionally contain fail-closed placeholders (`exit 1`) so accidental dispatch cannot report a false `PASS` or mutate staging before test scripts are reviewed and approved. |

---

## 2. Job-by-Job Execution Plan

All 6 jobs run strictly sequentially on `ubuntu-latest` (`working-directory: backend`) to prevent cross-job D1 write-budget races and `5 req / 10s` `RATE_LIMITER` saturation:

| Job ID | Needs | Environment Gate | Mode / Guard | Responsibility | Classification |
|---|---|---|---|---|---|
| `job_a_read_only_preflight` | None | None (read-only) | Always checks `approved_sha == 05890f7f...` | Verifies repo SHA, `wrangler.toml` bindings, CF account, staging Worker/D1 UUID/KV ID, deployed revisions, secret *names*, D1 migration status, and table row/settings snapshots. **0 mutations.** | **`DESIGNED`** |
| `job_b_deploy_staging` | `job_a_read_only_preflight` | `staging` (Manual approval) | `preflight_ok == 'true' && mode == 'full_staging_verify' && confirm == 'CONFIRM_STAGING_ONLY' && approved_sha == '05890f7f...'` | Checks out exact `05890f7f`, asserts `migrations/0005_accounts.sql` absent, injects Job B ephemeral `OWNER_ADMIN_TOKEN_HASH` & `CREDENTIAL_ENCRYPTION_KEY` (`--env staging`), deploys `wrangler deploy --env staging`, captures `staging_url`, checks `200` on `/admin/v1/session`. | **`DESIGNED`** |
| `job_c_admin_api_tests` | `job_a`, `job_b` | `staging` | Inherits Job B success | Rotates job-local ephemeral secrets, verifies all Phase 1B Admin endpoints paced `>= 2.2s` apart, tracks every created ID, deletes exact IDs in `finally`. | **`DESIGNED`** *(stub pending runner approval)* |
| `job_d_provider_tests` | `job_b`, `job_c` | `staging` | Inherits Job C success | Rotates job-local ephemeral secrets, snapshots & restores allowlist settings, runs HTTPS-443 mock + opt-in disposable provider key suites (`401`, `403`, `429`, `503`, timeout, network error, circuit/fallback, SSE), cleans tracked IDs in `finally`. | **`DESIGNED`** *(stub pending runner approval)* |
| `job_e_d1_budget_tests` | `job_b`, `job_d` | `staging` | Inherits Job D success | Rotates job-local ephemeral secrets, snapshots live settings, executes bounded low-cap D1 budget guard & synthetic `1999-12-10` recovery tests, restores exact pre-test settings + cleans tracked IDs in `finally`. | **`DESIGNED`** *(stub pending runner approval)* |
| `job_f_post_run_lockdown` | `job_a..e` | `staging` | `always() && mode == 'full_staging_verify' && confirm == 'CONFIRM_STAGING_ONLY' && job_b == 'success'` | Overwrites `OWNER_ADMIN_TOKEN_HASH` and `CREDENTIAL_ENCRYPTION_KEY` (`--env staging`) with fresh unprinted random secrets so no prior job key remains valid; audits final D1 row counts & `active_reservations = 0`. | **`DESIGNED`** |

---

## 3. Exact Read-Only Commands (`Job A — Preflight`)

Every command below performs strictly read-only inspection (`0` Cloudflare deploys, `0` D1/KV writes, `0` secret prints):

1. **Approved Commit & Config Pin Check:**
   ```bash
   ACTUAL_SHA=$(git rev-parse HEAD)
   test "$ACTUAL_SHA" = "05890f7f34627d567445b689896aa5eb5e1e4243"
   grep -q 'name = "relaynest-staging"' backend/wrangler.toml
   grep -q 'database_name = "relaynest-db-staging"' backend/wrangler.toml
   grep -q 'database_id = "fa9d6e73-3dd8-401d-84df-969e2a84912e"' backend/wrangler.toml
   grep -q 'id = "da6b62e6f1d946bd95a5526730ad1541"' backend/wrangler.toml
   ```
   - Status: **`VERIFIED`** against local `backend/wrangler.toml`.

2. **Cloudflare Account, D1 UUID, KV ID & Secret-Name Inspection (Read-Only REST + Wrangler):**
   ```bash
   # Account identity (name/ID only)
   curl -sf -H "Authorization: Bearer ${CLOUDFLARE_API_TOKEN}" \
     "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}"

   # D1 database identity (must match relaynest-db-staging / fa9d6e73-3dd8-401d-84df-969e2a84912e)
   curl -sf -H "Authorization: Bearer ${CLOUDFLARE_API_TOKEN}" \
     "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/d1/database/fa9d6e73-3dd8-401d-84df-969e2a84912e"

   # KV namespace presence (must include da6b62e6f1d946bd95a5526730ad1541)
   curl -sf -H "Authorization: Bearer ${CLOUDFLARE_API_TOKEN}" \
     "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/storage/kv/namespaces?per_page=100"

   # Deployed Worker revisions (--env staging ONLY)
   pnpm exec wrangler deployments list --env staging

   # Staging secret NAMES and types only (Cloudflare API never returns secret values)
   curl -sf -H "Authorization: Bearer ${CLOUDFLARE_API_TOKEN}" \
     "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/workers/scripts/relaynest-staging/secrets"
   ```
   - Status: **`DESIGNED`** (Live API responses **`NOT VERIFIED`** locally — Cloudflare credentials unavailable on ARM64 host).

3. **D1 Migration List & Table / Settings Baseline Snapshot (Read-Only):**
   ```bash
   pnpm exec wrangler d1 migrations list relaynest-db-staging --remote --env staging

   pnpm exec wrangler d1 execute relaynest-db-staging --remote --env staging --json \
     --command "SELECT
       (SELECT COUNT(*) FROM providers) AS providers,
       (SELECT COUNT(*) FROM credentials) AS credentials,
       (SELECT COUNT(*) FROM fallback_groups) AS fallback_groups,
       (SELECT COUNT(*) FROM models) AS models,
       (SELECT COUNT(*) FROM gateway_clients) AS gateway_clients,
       (SELECT COUNT(*) FROM gateway_requests) AS gateway_requests,
       (SELECT COUNT(*) FROM usage_events) AS usage_events,
       (SELECT COUNT(*) FROM usage_daily) AS usage_daily,
       (SELECT COUNT(*) FROM audit_events) AS audit_events,
       (SELECT COUNT(*) FROM alert_events) AS alert_events,
       (SELECT COUNT(*) FROM hosting_metrics) AS hosting_metrics,
       (SELECT COUNT(*) FROM d1_write_budget_daily) AS d1_write_budget_daily,
       (SELECT COUNT(*) FROM d1_write_reservations WHERE status = 'active') AS active_reservations,
       (SELECT COUNT(*) FROM settings) AS settings;"

   pnpm exec wrangler d1 execute relaynest-db-staging --remote --env staging --json \
     --command "SELECT key, value_json FROM settings ORDER BY key ASC;"
   ```
   - Status: **`DESIGNED`** (`NOT VERIFIED` against live D1 until Job A runs).

---

## 4. Staging Deployment Command Plan (`Job B — Deploy Staging Only`)

Execution occurs **only** after `job_a_read_only_preflight` passes, `mode == 'full_staging_verify'`, `confirm_staging_deploy == 'CONFIRM_STAGING_ONLY'`, `approved_sha == '05890f7f34627d567445b689896aa5eb5e1e4243'`, and GitHub Environment `staging` owner approval is granted:

```bash
# 1. Exact baseline integrity assertion (never deploy unapproved code or 0005_accounts.sql)
test "$(git rev-parse HEAD)" = "05890f7f34627d567445b689896aa5eb5e1e4243"
test ! -f backend/migrations/0005_accounts.sql

# 2. Generate masked ephemeral bootstrap secrets in Job B memory only
EPHEM_ADMIN="rna_$(openssl rand -hex 24)"
EPHEM_HASH=$(printf '%s' "$EPHEM_ADMIN" | sha256sum | awk '{print $1}')
EPHEM_ENC=$(openssl rand -base64 32)
echo "::add-mask::$EPHEM_ADMIN"
echo "::add-mask::$EPHEM_HASH"
echo "::add-mask::$EPHEM_ENC"

# 3. Apply strictly to --env staging (never production)
printf '%s' "$EPHEM_HASH" | pnpm exec wrangler secret put OWNER_ADMIN_TOKEN_HASH --env staging
printf '%s' "$EPHEM_ENC" | pnpm exec wrangler secret put CREDENTIAL_ENCRYPTION_KEY --env staging

# 4. Deploy --env staging only & verify authenticated readiness (retry for edge propagation)
DEPLOY_OUT=$(pnpm exec wrangler deploy --env staging 2>&1)
STAGING_URL=$(echo "$DEPLOY_OUT" | grep -Eo 'https://relaynest-staging\.[^[:space:]]+\.workers\.dev' | head -n 1)
test -n "$STAGING_URL"
curl -sf -H "Authorization: Bearer ${EPHEM_ADMIN}" "${STAGING_URL}/admin/v1/session"
```
- Classification: **`DESIGNED`** (Not executed in this task; existing dry-run verified on Linux CI `48766112247`).
- Note on Migrations: Job B deliberately runs **no** `wrangler d1 migrations apply`. If Job A detects pending migrations on `relaynest-db-staging`, the workflow flags a warning/gate before any Phase 1B test assumes `0004` exists; applying missing migrations `0001..0004` would require separate explicit confirmation.

---

## 5. Admin API Test Matrix (`Job C`)

- **Critical Constraint Verified (`wrangler.toml:51-54`):** `[env.staging.ratelimits]` enforces **`limit = 5, period = 10`** on `/admin/v1/*`. Every consecutive admin request in Job C MUST space `>= 2,200 ms` (or pause `11,000 ms` after any 4-call burst) and wait out `Retry-After` if an edge PoP burst overlaps, so tests never spuriously fail with `429`.

| ID | Case | Setup & Request Pattern (ID-Tracked) | Expected Assertion | Classification |
|---|---|---|---|---|
| C1 | `GET /admin/v1/requests` + Pagination & Filters | Seed 4 tagged `gateway_requests` rows (including 2 same-ms ties) with `req_p1b_*` IDs; query `?limit=2`, follow `next_cursor`, query `?status=success&client_id=...&model=...&since=...`, plus `?status=bad_val`. | Exact 4 rows without skips/dups; `next_cursor: null` at exact end; filters isolate target row; invalid status returns `422`. Clean exact `req_p1b_*` IDs in `finally`. | **`DESIGNED`** |
| C2 | `GET /admin/v1/usage/summary?since=` | Seed synthetic `usage_daily` & `usage_events` rows across `1999-12-01` and `1999-12-10` for tracked IDs `prov_p1b_*`/`cred_p1b_*` (historical dates won't collide with real traffic); test `group_by=day`, `provider`, `credential`, `model` with `?since=<1999-12-05>`. | All 4 groupings exclude `1999-12-01` rows while preserving `{ group_by, source, coverage, items }`. Exact `(date, provider_id, credential_id)` & `id` cleanup in `finally`. | **`DESIGNED`** |
| C3 | Composite `(created_at, id)` Cursor (`/usage/events`, `/audit`) | Seed 4 same-ms `usage_events` & audit 4 operations (or tagged `aud_p1b_*` rows); page `?limit=2` through `next_cursor` until `null`; also test malformed cursor `?cursor=123:` & legacy numeric cursor. | `0` skipped rows, `0` duplicates across same-ms boundary, `next_cursor: null` on exact page 2, `422` on malformed cursor, numeric cursor works. | **`DESIGNED`** |
| C4 | `PATCH /admin/v1/keys/:id` & Revoked Re-Enable Guard | Create temp `rn_` key via `POST /admin/v1/keys` (`id` tracked); `PATCH` `label`, `rate_limit_per_min`, `enabled: false` -> verify `/v1/models` `401`; `PATCH` `enabled: true` -> `/v1/models` `200`; `POST .../revoke` -> verify `PATCH { enabled: true }` returns `409 conflict`; confirm `key.update` in `/audit`. | Masked key DTO returned (`key_hash` absent); temporary disable/enable enforces gateway access; `409` blocks re-enabling revoked key; audit entry present. Delete exact `gateway_clients` & `audit_events` IDs in `finally`. | **`DESIGNED`** |
| C5 | `POST /admin/v1/providers/:id/reset-health` & `last_failure_at` | Create temp provider (`openai_compatible`), trigger/seed failure state (`circuit_open_until > now`, `consecutive_failures = 2`, `last_failure_at != null`) using D1 targeted `WHERE id = ?` (or `.invalid` failure), verify `GET /providers/:id` & `/dashboard` expose `last_failure_at`, call `POST .../reset-health`. | Returns `200` with `health_status: 'unknown'`, `consecutive_failures: 0`, `circuit_open_until: null`, `last_error_code: null`, `last_failure_at: null`, and `provider.reset_health` audit record. | **`DESIGNED`** |
| C6 | `generic_http` Unsupported `/test` Safety | Create temp `generic_http` provider + dummy encrypted credential; pre-set `consecutive_failures = 1` & `circuit_open_until`; call `POST /providers/:id/test` & `POST /credentials/:id/test`. | Both return `200` with `ok: false, supported: false, outcome: 'unsupported', latency_ms: 0`; provider/credential health, circuit, and `alert_events` show **0 mutations**. | **`DESIGNED`** |
| C7 | Hosting `worker_subrequests_daily` | Check `GET /admin/v1/hosting` baseline; unless `enable_analytics_refresh_test == true` (with `CF_ANALYTICS_TOKEN`), insert 1 tagged `hosting_metrics` row (`id = 'hmt_p1b_...'`, `metric_name = 'worker_subrequests_daily'`, `metric_value = 321`) + verify `GET /admin/v1/hosting` & `/dashboard` expose `worker_subrequests_daily.value === 321`; delete exact `id` in `finally`. | `worker_subrequests_daily` `MetricEnvelope` returned cleanly alongside `worker_requests`, `worker_errors`, `worker_cpu_p50_us`; existing fields intact for Flutter Stage 4 compatibility. | **`DESIGNED`** *(Live CF refresh **`BLOCKED`** without `CF_ANALYTICS_TOKEN` & `CF_ACCOUNT_ID`)* |

---

## 6. Provider Test Matrix (`Job D`)

- **SSRF & Production Credential Guard Verified (`backend/src/utils/ssrf.ts:123-195`):** Because `ENVIRONMENT = "staging"` rejects `http://`, IP literals, `localhost`, and non-443 ports with `422`, **Part 1 (Controlled Mock)** MUST use an owner-controlled HTTPS port-443 endpoint (`mock_provider_base_url`) temporarily added to `security.provider_host_allowlist` (after snapshotting exact prior allowlist!). **Part 2 (Disposable Free-Tier Keys)** runs ONLY when `enable_disposable_provider_keys == true` AND matching GitHub Environment secrets exist (missing keys are logged explicitly as `NOT EXECUTED — key not configured`).

### Part 1 — Owner-Controlled HTTPS-443 Mock Tests

| ID | Case | Mock Setup | Key Assertions | Classification |
|---|---|---|---|---|
| P1 | `401` Auth Failure | Mock `/models` returns HTTP `401` JSON `{ error: { code: "invalid_api_key", message: "bad key" } }` | `POST /credentials/:id/test` -> `outcome: 'auth_failed'`, `provider_status: 401`, `credential.health_status: 'invalid'`, `credential_invalid` alert created; credential excluded from `/v1/chat/completions` routing. | **`DESIGNED`** |
| P2 | `403` **Provider-Specific Verification Case** | Subcase A: Mock returns JSON `{ error: { status: "PERMISSION_DENIED", code: "permission_denied" } }` (API auth/permission error).<br>Subcase B: Mock returns Cloudflare/WAF-style HTML `403 Forbidden` (non-JSON body). | **Code Behavior Verified:** Both `OpenAICompatibleAdapter` (`normalize.ts:73-82`) and `GeminiAdapter` (`gemini.adapter.ts:192`) map any `HTTP 403` to `credentialInvalid: true` -> `outcome: 'auth_failed'` -> `health_status: 'invalid'`.<br>**Preflight Risk Note:** Subcase B proves whether a transient CDN/WAF `403` from a proxied upstream incorrectly marks a valid key `invalid` (`credential_invalid`), guiding whether future hardening should inspect `content-type`/WAF headers on `403`. | **`VERIFIED` (Code)** / **`DESIGNED` (Staging Check)** |
| P3 | `429` + `Retry-After` | Mock `/models` returns `429` with `Retry-After: 45` header. | `outcome: 'rate_limited'`, `provider_status: 429`, `retry_after_seconds: 45`, `credential.health_status: 'cooldown'` (**NOT `'invalid'`**), `provider_rate_limited` alert. | **`DESIGNED`** |
| P4 | `503` Upstream Failure | Mock `/models` returns HTTP `503`. | `outcome: 'upstream_unavailable'`, `provider_status: 503`, `credential.health_status: 'degraded'` (**NOT `'invalid'`**), zero `credential_invalid` alerts. | **`DESIGNED`** |
| P5 | Timeout | Configure temp provider `timeout_ms: 1000`, mock delays `3000ms` (using a `fresh` throwaway provider/cred so circuit/latency stays isolated). | `outcome: 'timeout'`, `credential.health_status: 'degraded'`, `last_error_code: 'provider_timeout'` (**NOT `'invalid'`**). | **`DESIGNED`** |
| P6 | Network Error | Add `nonexistent-p1b-probe.invalid` temporarily to `security.provider_host_allowlist` alongside mock host; call `POST /credentials/:id/test`. | `outcome: 'network_error'`, `credential.health_status: 'degraded'`, `last_error_code: 'network_error'` (**NOT `'invalid'`**). | **`DESIGNED`** |
| P7 | Circuit Breaker & Fallback | 2 providers in temp group (`max_total_attempts = 3`, `circuit_failure_threshold = 2`): Priority 1 mock returns `503`, Priority 2 mock returns `200` JSON completion. | Call 1: P1 fails (`consecutive_failures = 1`), falls back to P2 (`200`, `attempts = 2`). Call 2: P1 fails (`consecutive_failures = 2`, `last_failure_at != null`, `circuit_open_until > now`), falls back to P2 (`200`). Call 3: P1 skipped by open circuit (`attempts = 1` directly on P2). `POST /providers/:p1/reset-health` clears circuit cleanly. | **`DESIGNED`** |
| P8 | Mock SSE Streaming | Gateway `POST /v1/chat/completions` (`stream: true`) against Priority 2 mock SSE endpoint. | Streams valid OpenAI `data: ...` chunks + single `data: [DONE]`; updates `gateway_requests` + `usage_events` + `usage_daily`. | **`DESIGNED`** |

### Part 2 — Disposable Free-Tier Provider API Keys (`enable_disposable_provider_keys == true`)

All real keys MUST be disposable staging/free-tier keys injected exclusively via masked GitHub Environment `staging` secrets (`STAGING_TEST_OPENROUTER_KEY`, `STAGING_TEST_GROQ_KEY`, `STAGING_TEST_GEMINI_KEY`, `STAGING_TEST_CEREBRAS_KEY`), decrypted only inside `relaynest-staging` ephemeral runtime, and **all created credential/provider rows deleted in `finally`**:

| Provider | Adapter Resolved | Planned Smoke Checks | Secret Used | Classification |
|---|---|---|---|---|
| **OpenRouter** | `OpenRouterAdapter` (`openrouter.ai`) | `POST /credentials/:id/test` (`/key` + quota snapshots), `GET /providers/:id/remote-models`, free `:free` non-stream + SSE `/v1/chat/completions`, dummy bad key `401` check. | `STAGING_TEST_OPENROUTER_KEY` | **`DESIGNED`** *(Executes only if secret provided)* |
| **Groq** | `GroqAdapter` (`api.groq.com/openai/v1`) | `POST /credentials/:id/test`, header rate-limit snapshot extraction, `/v1/chat/completions` non-stream + SSE, provider-specific `401`/`403` body verification. | `STAGING_TEST_GROQ_KEY` | **`DESIGNED`** *(Executes only if secret provided)* |
| **Gemini** | `GeminiAdapter` (`generativelanguage.googleapis.com/v1beta`) | `POST /credentials/:id/test` (`/models`), JSON + SSE `:streamGenerateContent` translation, invalid key `400`/`401`/`403` `PERMISSION_DENIED`/`API_KEY_INVALID` check. | `STAGING_TEST_GEMINI_KEY` | **`DESIGNED`** *(Executes only if secret provided)* |
| **Cerebras** | `CerebrasAdapter` (`api.cerebras.ai/v1`) | `POST /credentials/:id/test`, `/v1/chat/completions`, header quota snapshot check. | `STAGING_TEST_CEREBRAS_KEY` | **`DESIGNED`** *(Executes only if secret provided)* |

---

## 7. D1 Budget Safety Design (`Job E`)

Code verified: `backend/migrations/0004_d1_write_budget.sql`, `backend/src/services/write-budget.service.ts`, `backend/src/repositories/write-budget.repository.ts`, `backend/src/routes/gateway.routes.ts`.

### Strict Budget & Cleanup Guarantees
1. **No Account Quota Exhaustion:** Never trigger hard-stop (`99.5%`) against the real `100,000 rows_written/day` Free Plan limit. Instead:
   - **Pre-Test Settings Snapshot:** Job E first reads `GET /admin/v1/settings` and stores exact original JSON values of `security.d1_write_guard_enabled` and `plan.d1` in memory (**never assuming `'false'` or default values**!).
   - **Temporary Synthetic Test Cap:** Set `security.d1_write_guard_enabled = true` and temporarily override `plan.d1` `{ ..., rows_written_per_day: 200 }` (`hardStopCap = floor(200 * 0.995) = 199`). Total real D1 physical writes spent by Job E stay `< 350` rows (<0.35% of Cloudflare Free Plan `100,000/day`).
   - **Synthetic UTC Date Isolation (`1999-12-10`) for Recovery Tests:** Abandoned-reservation recovery tests (`expires_at <= now`) insert tagged `d1_write_reservations` (`id = 'rsv_p1b_exp_*'`, `request_id = 'req_p1b_exp_*'`, `utc_date = '1999-12-10'`) alongside `d1_write_budget_daily` (`utc_date = '1999-12-10'`) so staging `today` accounting cannot be corrupted even temporarily before `finally` runs.
2. **Exact Tests Included:**
   - **E1 — Reservation & Reconciliation:** Live `POST /v1/chat/completions` against HTTPS-443 mock (`status = 200`); verify exact reconciled delta in `d1_write_budget_daily` (`reserved_writes == 0`, `observed_writes > 0`, `estimated_writes > 0`) and `d1_write_reservations.status == 'reconciled'`.
   - **E2 — Multi-Attempt Accounting:** P1 (`503`) -> P2 (`200`) live request; verify both failed + successful `usage_events`, `usage_daily`, provider failure write, and `gateway_requests` are reconciled into `observed_writes` / `estimated_writes`.
   - **E3 — Stream Heartbeat Lease Extension:** Live SSE stream against mock SSE emitting delayed chunks over an extended test interval; verify `d1_write_reservations` upgrades `is_streaming = 1`, `expires_at` advances, and stream completes `[DONE]` + reconciles to `reserved_writes = 0`. *(Note: Staging Worker HTTP heartbeat interval uses Worker default `60_000ms` unless test uses long >65s stream or CI-side direct `WriteBudgetService` remote D1 call as proven in Run `48744659575`; this tradeoff is flagged in Section 12 Risks!)*
   - **E4 — Expired Reservation Recovery:** Seed `d1_write_reservations` row on `1999-12-10` with `status = 'active'` and `expires_at = now - 60000` (plus matching non-expired active control row `expires_at = now + 300000`), invoke `recoverExpiredReservations` (or opportunistic recovery check), confirm ONLY the expired row moves to `'recovered'` and the active control row stays `'active'`.
   - **E5 — `99.5%` Hard Stop & Zero Post-Stop Writes:** With temporary `plan.d1.rows_written_per_day = 200` (`hardStopCap = 199`), pre-seed today's `d1_write_budget_daily.observed_writes = 199` (saving any pre-existing today row values first!), call `POST /v1/chat/completions` -> assert **HTTP `503`**, **`Retry-After > 0`**, and confirm **zero new rows** written to `d1_write_reservations`, `usage_events`, `gateway_requests`, or `observed_writes` after the 503 response.
3. **Strict ID-Scoped `finally` Cleanup & Failure Enforcement:**
   - Track EVERY created ID (`providerIds`, `credentialIds`, `groupIds`, `modelIds`, `keyIds`, `reservationIds`, `requestIds`, `usageEventIds`, `alertIds`, `auditIds`, `testUtcDates`).
   - Run cleanup strictly via API `DELETE` endpoints + targeted D1 SQL `WHERE id IN (...)` / `WHERE utc_date IN (...)` inside `try { ... } finally { ... }` — **NEVER** `DELETE FROM table` without exact ID/synthetic-date predicate!
   - Restore exact snapshotted `settings` (`security.d1_write_guard_enabled`, `plan.d1`, plus today's `d1_write_budget_daily` pre-test values if a row existed beforehand).
   - **Cleanup Error Handling:** If ANY cleanup API call or D1 delete/restore returns non-2xx / throws, catch and collect errors, run remaining cleanup steps cleanly, and **rethrow / `exit 1` so workflow marks Job E as FAILED**.

---

## 8. Secret Lifecycle Design (`Job F — Secret Safety`)

| Aspect | Classification | Design Specification |
|---|---|---|
| Production Secret Separation | **`DESIGNED` / `VERIFIED`** | Production tokens (`OWNER_ADMIN_TOKEN_HASH`, `CREDENTIAL_ENCRYPTION_KEY`) and production AI provider keys are **NEVER** present in staging workflow inputs, `HAVENORA1/RelayNest` repo secrets, or test payloads. |
| Cross-Runner Secret Constraint | **`VERIFIED`** | GitHub Actions silently strips `::add-mask::` secrets passed through `GITHUB_OUTPUT`, and unmasked outputs risk leaking tokens across logs/APIs. Therefore, ephemeral tokens are **NEVER passed between GitHub Actions jobs via outputs or artifacts**. |
| Per-Job Runner-Local Ephemeral Rotation | **`DESIGNED`** | Jobs `B`, `C`, `D`, and `E` each generate their own fresh `rna_` admin token (`EPHEM_ADMIN`) and `32`-byte AES-GCM key (`EPHEM_ENC`) inside single-runner memory (`::add-mask::`), hash `EPHEM_ADMIN` via SHA-256, upload via `wrangler secret put ... --env staging`, poll `/admin/v1/session` for `200`, and let process exit destroy the plaintext secrets permanently. |
| Irreversibility of Overwritten Worker Secrets | **`VERIFIED` Risk** | **Cloudflare does not permit reading back previous Worker secret plaintext or hashes once overwritten.** Therefore, running `wrangler secret put OWNER_ADMIN_TOKEN_HASH --env staging` / `CREDENTIAL_ENCRYPTION_KEY --env staging` permanently replaces whatever persistent secret previously existed on `relaynest-staging`. *(Note: `relaynest-db-staging` was historically empty of credentials (`0` rows); any future manual persistent credentials encrypted with an older key would become undecryptable after rotation.)* |
| Safe Post-Run State (`Job F`) | **`DESIGNED`** | On `if: always()` whenever Job B deployed, `job_f_post_run_lockdown` rotates `OWNER_ADMIN_TOKEN_HASH` and `CREDENTIAL_ENCRYPTION_KEY` on `relaynest-staging` one final time to fresh unprinted random values (`openssl rand`). Result: `relaynest-staging` remains locked (`401` on all external admin guesses, `0` stored credentials in D1) until either another authorized CI run executes or the owner explicitly puts new persistent staging secrets via Cloudflare dashboard / Wrangler. |
| Disposable Third-Party Keys (`Job D`) | **`DESIGNED`** | Stored encrypted inside staging D1 only for the lifespan of Job D's single ephemeral `CREDENTIAL_ENCRYPTION_KEY`, deleted cleanly inside Job D `finally` (`DELETE /admin/v1/credentials/:id`), then rendered mathematically undecryptable when Job E/F rotates `CREDENTIAL_ENCRYPTION_KEY`. |

---

## 9. Cleanup and Rollback Design

1. **Per-Job Tracked Cleanup (`try / finally`):**
   - Every job `C`, `D`, `E` maintains explicit ID arrays (`createdProviders`, `createdCredentials`, `createdGroups`, `createdModels`, `createdKeys`, `createdRequests`, `createdAuditIds`, etc.) and deletes strictly those IDs (`WHERE id IN (...)`), plus KV cache invalidation (`DELETE /admin/v1/groups/:id` triggers `invalidatePublicModelsCache()`).
   - Original `settings` captured cleanly at start of each mutating job (`security.d1_write_guard_enabled`, `plan.d1`, `security.provider_host_allowlist`) are restored verbatim via `PATCH /admin/v1/settings` + targeted D1 cleanup of `usage_daily` / `d1_write_budget_daily` synthetic rows.
2. **Zero Broad `DELETE` Policy:**
   - Existing `.github/workflows/staging-verify.yml` lines 281–282 (`DELETE FROM audit_events; DELETE FROM gateway_clients; DELETE FROM rate_limit_windows;`) MUST **NEVER** be copied into Phase 1B runners; every D1 cleanup query MUST scope strictly by owned primary key or synthetic test date (`1999-12-10`).
3. **Post-Run Audit (`Job F`):**
   - Compares final table row counts in `relaynest-db-staging` (`providers`, `credentials`, `fallback_groups`, `models`, `gateway_clients`, `active_reservations`) against Job A's preflight snapshot.
4. **Staging Worker Rollback Procedure (If `05890f7f` Exhibits Staging Issues):**
   - Strictly isolated `--env staging`:
     ```bash
     pnpm exec wrangler rollback --env staging
     ```
     or re-deploy previous known-good `main` commit (`857a37aa4b87e1cd3464d48f61ca617ebcfd3fca`) using `--env staging`. Production Worker (`relaynest`) and schema (`0001`–`0004`) require zero changes.

---

## 10. GitHub Environment Protection Verification

Direct read-only GitHub REST API checks performed during this review:
- `GET /repos/HAVENORA1/RelayNest/environments` -> **`200 {"total_count":0,"environments":[]}`** (**`VERIFIED`: No GitHub Environments configured yet**).
- `GET /repos/HAVENORA1/RelayNest/branches/main/protection` -> **`404 {"message":"Branch not protected"}`** (**`VERIFIED`: `main` currently unprotected**).

**Recommended Configuration Before Running Mutating Jobs `B..F`:**
1. Create GitHub Environment **`staging`** in `HAVENORA1/RelayNest` (*Settings -> Environments -> New environment*, available free on public repositories).
2. Enable **Required reviewers** on `staging` (adding repository owner `HAVENORA1`) so `job_a_read_only_preflight` runs freely, while `job_b_deploy_staging` pauses for explicit UI click approval before any secret update or `wrangler deploy --env staging` runs.
3. Optionally move/mirror `CLOUDFLARE_API_TOKEN` & `CLOUDFLARE_ACCOUNT_ID` cleanly under Environment `staging` (or retain repo secrets for `Job A` read-only preflight + use Environment `staging` gate + optional `STAGING_TEST_*` secrets inside `staging` Environment).

---

## 11. Failure Handling

1. **Preflight Mismatch (`Job A` Fail-Closed):** Mismatched `approved_sha`, non-matching CF account ID, wrong D1 UUID (`!= fa9d6e73-3dd8-401d-84df-969e2a84912e`), missing KV namespace (`!= da6b62e6f1d946bd95a5526730ad1541`), or `wrangler.toml` mismatch immediately exits `1`, preventing `Jobs B..F` from starting.
2. **Missing Staging Approval Guard:** Running `workflow_dispatch` with default `mode = 'read_only_preflight'` executes ONLY Job A. Missing `CONFIRM_STAGING_ONLY` or wrong `approved_sha` skips `Jobs B..F`.
3. **Secret Propagation Latency:** Right after `wrangler secret put --env staging`, each job polls `/admin/v1/session` up to 5 times (`3s` intervals) before failing instead of flaking on edge propagation.
4. **Staging `RATE_LIMITER` (`5 / 10s`) Backoff:** Paces requests `>= 2,200 ms` apart; logs any unexpected `429` outside intentional rate-limit tests.
5. **Cleanup Failure Fails Workflow:** Any failure during `finally` restoration (ID deletion or settings restoration) sets non-zero exit code so hidden leaked rows/settings can never pass silently.
6. **Always Run Lockdown (`Job F`):** Uses `if: always() && ... && needs.job_b_deploy_staging.result == 'success'` so even if Job C, D, or E crashes mid-test, Job F re-scrambles staging secrets and inspects leftover D1 state.

---

## 12. Remaining Risks

1. **`workflow_dispatch` Branch Ref Placement vs Exact `05890f7f` SHA:** GitHub Actions only allows dispatching a workflow file that already exists on GitHub in `HAVENORA1/RelayNest`. Adding `.github/workflows/phase1b-staging-verify.yml` to a branch or `main` creates a commit newer than `05890f7f34627d567445b689896aa5eb5e1e4243`; therefore `.github/workflows/phase1b-staging-verify.yml` explicitly checks out `ref: ${{ inputs.approved_sha }}` (`05890f7f...`) inside every job rather than relying on `github.sha == 05890f7f` (`actions/checkout` pins tested code cleanly!). **Notice:** Until the workflow file is pushed to a branch/main after owner approval, it cannot be dispatched via GitHub Actions.
2. **Real Live SSE `60s` Heartbeat Window in `Job E`:** Because `DEFAULT_HEARTBEAT_INTERVAL_MS = 60_000` is baked into `gateway.routes.ts` when invoked over HTTP, verifying an actual heartbeat increment via deployed HTTP Worker requires holding an SSE stream open `>= 65s` (hitting Worker wall-clock / CI timing considerations), whereas Run `48744659575` verified fast-interval `WriteBudgetService` heartbeats against `relaynest-db-staging` via `tests/d1-write-budget-guard` harness (`2s`). Plan both explicitly.
3. **`403` Upstream CDN/WAF Ambiguity (`Job D`):** Current code treats any HTTP `403` as `credentialInvalid: true` (`auth_failed` -> `invalid`). Testing non-JSON WAF-style `403` in `Job D` exposes whether upstream Cloudflare/CDN blocks risk false credential invalidation.
4. **Shared Free Plan `100,000 rows_written/day` Account Ceiling:** All D1 databases under `CLOUDFLARE_ACCOUNT_ID` share the same 100k daily write quota; keep test volume small (`< 500` rows total).
5. **Staging Secret Overwrite Permanence:** Ephemeral secret rotation overwrites persistent staging `OWNER_ADMIN_TOKEN_HASH` and `CREDENTIAL_ENCRYPTION_KEY`; previous values cannot be recovered from Cloudflare.
6. **No GitHub Environment / `main` Branch Protection Currently Enabled:** Observed `0` environments and `404` branch protection on `HAVENORA1/RelayNest`. Manual `staging` environment setup is recommended before authorizing write jobs.

---

## 13. Exact Owner Approvals Required Before Next Step

To transition from **Design & Review** to **Execution**, explicit owner approval is needed for:

1. **Workflow Draft Review & Placement Approval:**
   - Approve committing `.github/workflows/phase1b-staging-verify.yml` (and replacing `Jobs C/D/E` fail-closed stubs with the approved TypeScript/Node verification scripts cleanly on a staging verification branch — or temporary PR/commit — while keeping `main` runtime source pinned at `05890f7f`).
2. **Phase 1 Authorization (`Job A` Read-Only Preflight):**
   - Authorize running **ONLY** `mode: read_only_preflight` first to capture live `relaynest-staging` revision, `relaynest-db-staging` `migrations list` (`0001`–`0004` verification), secret names, and baseline row counts.
3. **GitHub `staging` Environment Creation:**
   - Confirm whether to create the protected `staging` GitHub Environment (with owner required reviewer) before running `Jobs B..F`.
4. **Phase 2 Authorization (`Jobs B..F` Mutating Staging Run):**
   - Explicit authorization for `CONFIRM_STAGING_ONLY`: deploying `05890f7f` to `relaynest-staging` (`--env staging`), overwriting staging ephemeral secrets (locking afterwards in Job F), temporarily toggling `security.d1_write_guard_enabled` & low `plan.d1` test cap (`200`), and restoring exact baseline settings.
5. **External Target Inputs (`Job D` & `Job C` Analytics):**
   - Supply owner-controlled HTTPS-443 mock endpoint URL (`mock_provider_base_url`) for `Job D`/`Job E` Worker HTTP tests.
   - Confirm whether optional disposable staging provider API keys (`STAGING_TEST_OPENROUTER_KEY`, `STAGING_TEST_GROQ_KEY`, `STAGING_TEST_GEMINI_KEY`, `STAGING_TEST_CEREBRAS_KEY`) and/or `CF_ANALYTICS_TOKEN` should be configured in `staging` Environment secrets.
