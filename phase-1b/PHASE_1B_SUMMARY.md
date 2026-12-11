# RelayNest — Phase 1B Completion Report

**Date:** 2026-12-11  
**Repository:** `HAVENORA1/RelayNest` (local clone: `/data/user/0/ai.antigem/files/home/projects/relaynest-backend`)  
**Base Commit (`main`):** `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca`  
**Feature Branch:** `fix/phase-1b-backend-correctness` (local only; **not pushed and not merged**)  
**Authorization Scope:** Phase 1B Targeted Backend Correctness Fixes & Additive Admin API Readiness

---

## 1. Files Changed

### Modified Backend Source Files (23)
1. `backend/src/adapters/adapter.interface.ts` — Added `AdapterTestOutcome` union and optional structured classification fields (`supported`, `outcome`, `providerStatus`, `providerCode`, `retryAfterSeconds`, `credentialInvalid`) to `AdapterTestResult`.
2. `backend/src/adapters/normalize.ts` — Added shared `mapClassifiedErrorToTestOutcome`, `classifyTestConnectionException`, and `executeHttpConnectionTest` helpers to deduplicate probe HTTP execution and error/timeout classification across adapters.
3. `backend/src/adapters/generic-http.adapter.ts` — Updated `GenericHttpAdapter.testConnection` to return `{ ok: false, supported: false, outcome: 'unsupported', latencyMs: 0, ... }`.
4. `backend/src/adapters/openai-compatible.adapter.ts` — Switched `testConnection` to `executeHttpConnectionTest`.
5. `backend/src/adapters/openrouter.adapter.ts` — Switched `testConnection` to `executeHttpConnectionTest` while preserving `/key` quota snapshot parsing.
6. `backend/src/adapters/gemini.adapter.ts` — Switched `testConnection` to `executeHttpConnectionTest`.
7. `backend/src/container.ts` — Passed `routingRepo` into `CredentialService` so `429` credential test cooldown honors active `routing_policies.cooldown_seconds`.
8. `backend/src/middleware/validation.middleware.ts` — Added `PaginationCursor`, composite `<createdAt>:<id>` cursor parsing with legacy numeric fallback in `parsePaginationQuery`, and shared `buildCompositeCursorClause` + `sliceCompositeCursorPage` helpers.
9. `backend/src/repositories/audit.repository.ts` — Updated `AuditRepository.list` to use composite `(created_at, id)` predicate via `buildCompositeCursorClause`.
10. `backend/src/services/audit.service.ts` — Added `AuditService.listPage(limit, cursor)` using `limit + 1` lookahead and `sliceCompositeCursorPage`.
11. `backend/src/routes/admin/audit.routes.ts` — Switched `GET /admin/v1/audit` to `services.audit.listPage(limit, cursor)`, preserving `{ data: { items, next_cursor } }`.
12. `backend/src/repositories/keys.repository.ts` — Added `KeysRepository.update(id, patch)` for in-place `label`, `enabled`, and `rate_limit_per_min` updates.
13. `backend/src/schemas/admin.schema.ts` — Added strict `KeyUpdateSchema` requiring at least one of `label`, `enabled`, or `rate_limit_per_min`.
14. `backend/src/services/gateway-key.service.ts` — Added `GatewayKeyService.update(id, input)` with revoked-key re-enable guard (`409 conflict`) and `key.update` audit logging.
15. `backend/src/routes/admin/keys.routes.ts` — Added `PATCH /admin/v1/keys/:id`.
16. `backend/src/repositories/providers.repository.ts` — Added `ProvidersRepository.resetHealthManual(id, now)`.
17. `backend/src/services/provider.service.ts` — Added `last_failure_at` to `ProviderDto`/`toProviderDto`, guarded `generic_http`/unsupported tests against health/circuit/alert mutations in `testConnection`, and added `ProviderService.resetHealth(id)`.
18. `backend/src/routes/admin/providers.routes.ts` — Added `POST /admin/v1/providers/:id/reset-health`.
19. `backend/src/services/credential.service.ts` — Guarded `generic_http`/unsupported credential tests non-mutatingly and classified `401`/`403`, `429`, `503`/5xx, timeout, network error, redirect, and other errors via `applyTestHealthOutcome` without marking credentials `invalid` on transient failures.
20. `backend/src/repositories/usage.repository.ts` — Fixed `?since=` filtering in `summarizeUsage()` for `day`, `provider`, and `credential`; updated `listUsageEvents()` to use `buildCompositeCursorClause`; added `listGatewayRequests()`.
21. `backend/src/services/usage.service.ts` — Updated `listEvents()` to use `limit + 1` lookahead and composite `next_cursor`; added `listRequests()`.
22. `backend/src/routes/admin/usage.routes.ts` — Extracted `parseOptionalSinceMs()` and added `GET /admin/v1/requests`.
23. `backend/src/services/hosting-metrics.service.ts` — Exposed `worker_subrequests_daily` in `HostingMetricsService.getHostingReport()`.

### New Test & Report Files (2)
1. `backend/tests/phase1b-correctness.test.ts` — Regression suite covering all Phase 1B fixes and additive admin endpoints (5 comprehensive integration/regression tests).
2. `PHASE_1B_COMPLETION_REPORT.md` — This completion report.

### Explicitly Untouched Scope Verification
- `backend/migrations/`: **Unchanged** (`0001_init.sql`, `0002_seed_defaults.sql`, `0003_circuit_window.sql`, `0004_d1_write_budget.sql` only; no `0005_accounts.sql` created or applied).
- `docs/00-master-spec.md`: **Unchanged** (`sha256sum`: `cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef`).
- Account Architecture: `accountsSchemaActive` guard flags untouched; no Account Architecture changes made.
- Flutter Android source (`mobile/` in `HAVENORA1/Tikala` workspace `/projects/relaynest/mobile`): **Unchanged**.
- Staging/Production Cloudflare resources: **Untouched**; no deploy, push, or merge executed.

---

## 2. Root Causes & Fix Descriptions

### Task 1 — Usage Summary `?since=` Filtering
- **Root Cause:** `UsageRepository.summarizeUsage(groupBy, sinceMs)` previously applied `WHERE created_at >= ?` only on `groupBy === 'model'` (`usage_events`), while ignoring `sinceMs` completely in the `groupBy === 'day'` and `groupBy === 'provider' | 'credential'` SQL queries against `usage_daily`.
- **Fix:** Consolidated the three `usage_daily` summary queries into one parameterized query builder keyed by allowed grouping column (`date`, `provider_id`, `credential_id`) and applied `WHERE date >= ?` using `utcDateString(sinceMs)` when `sinceMs !== undefined`, preserving `{ group_by, source, coverage, items }`.

### Task 2 — Provider Test Health Safety (`generic_http`)
- **Root Cause:** `GenericHttpAdapter.testConnection()` returned `{ ok: false, latencyMs: 0, ... }`, causing `ProviderService.testConnection()` to treat it as an upstream connectivity failure: setting `providers.health_status = 'degraded'`, incrementing `consecutive_failures`, setting `last_error_code = 'test_failed'`, updating `last_health_check_at`, and raising a `provider_unavailable` alert.
- **Fix:** Marked `GenericHttpAdapter.testConnection()` with `supported: false, outcome: 'unsupported'`. In both `ProviderService.testConnection()` and `CredentialService.testCredential()`, `generic_http` / unsupported results short-circuit cleanly with `{ ok: false, supported: false, outcome: 'unsupported', latency_ms: 0, message }` without decrypting credentials, performing upstream `fetch` calls, mutating provider/credential health or circuit state, or creating alerts.

### Task 3 — Credential Test Classification
- **Root Cause:** Adapters dropped structured error classification inside `testConnection()`, returning only `{ ok: false, latencyMs, messageSafe }`, and `fetch()` exceptions fell into a generic catch block. `CredentialService.testCredential()` then marked any `!result.ok` outcome as `health_status = 'invalid'` (`last_error_code = 'test_failed'`) and raised a critical `credential_invalid` alert—including transient `503`s, `429`s, network timeouts, and unsupported `generic_http` tests.
- **Fix:** Added structured classification (`auth_failed`, `rate_limited`, `upstream_unavailable`, `timeout`, `network_error`, `redirect`, `error`, `unsupported`, `ok`) via shared `executeHttpConnectionTest` and `classifyTestConnectionException` helpers. Updated `CredentialService.applyTestHealthOutcome()` so:
  - `401`/`403` (`auth_failed` / `credentialInvalid`): marks `health_status = 'invalid'` and raises deduped critical `credential_invalid` alert.
  - `429` (`rate_limited`): sets `health_status = 'cooldown'` with `Retry-After` or active policy exponential backoff cooldown and raises warning `provider_rate_limited` alert (preserving `'invalid'` if already invalid).
  - `503`/5xx (`upstream_unavailable`), `TimeoutError`/`AbortError`/504/408 (`timeout`), `network_error`, `redirect`, `error`: sets `'degraded'` (never `'invalid'`, preserving `'invalid'` only if already `'invalid'`) with specific `last_error_code` (`provider_timeout`, `network_error`, `unexpected_redirect`, `http_<status>`, or provider code), keeping eligible credentials routable and creating zero false `credential_invalid` alerts.
  - `generic_http` (`unsupported`): completely non-mutating.

### Task 4 — Composite `(created_at, id)` Pagination Correctness
- **Root Cause:** `UsageRepository.listUsageEvents()` and `AuditRepository.list()` filtered with strict `WHERE created_at < ?` and encoded `next_cursor` as `String(last.created_at)` whenever `rows.length === limit`. Multiple events created within the same millisecond boundary were skipped on page transitions, and exact-multiple total counts caused a trailing empty page.
- **Fix:** Updated `parsePaginationQuery()` to accept composite `<createdAt>:<id>` cursors (plus backward-compatible numeric timestamp cursors) and reject malformed cursors with `422 validation_failed`. Updated `UsageRepository.listUsageEvents()` and `AuditRepository.list()` to apply `WHERE (created_at < ? OR (created_at = ? AND id < ?))` via `buildCompositeCursorClause()`, and updated `UsageService.listEvents()` and `AuditService.listPage()` to fetch `limit + 1` rows and slice via `sliceCompositeCursorPage()` so same-millisecond ties neither skip nor duplicate rows and exact-end pages emit `next_cursor: null`.

### Task 5 — Additive Admin API Readiness
- **`GET /admin/v1/requests`:** Implemented paginated listing over `gateway_requests` (`UsageRepository.listGatewayRequests()`, `UsageService.listRequests()`, `usage.routes.ts`) using composite `(created_at, id)` keyset pagination (`limit`, `cursor`) and validated optional filters (`status`, `client_id`, `model`, `since`).
- **`PATCH /admin/v1/keys/:id`:** Added `KeyUpdateSchema`, `KeysRepository.update()`, `GatewayKeyService.update()`, and `PATCH /keys/:id` allowing in-place edits of `label`, `enabled`, and `rate_limit_per_min` without rotating secrets, returning `409 conflict` if attempting to re-enable a permanently revoked key (`revoked_at !== null`) and recording `key.update` in `audit_events`.
- **`POST /admin/v1/providers/:id/reset-health`:** Added `ProvidersRepository.resetHealthManual()`, `ProviderService.resetHealth()`, and `POST /providers/:id/reset-health` to reset `health_status` to `'unknown'`, clear `consecutive_failures = 0`, `circuit_open_until = NULL`, `last_error_code = NULL`, and `last_failure_at = NULL`, and record `provider.reset_health` in `audit_events`.
- **Provider `last_failure_at`:** Exposed `last_failure_at: row.last_failure_at ?? null` on `ProviderDto` and `toProviderDto()`.
- **Hosting `worker_subrequests_daily`:** Added `readCloudflareMetricEnvelope('worker_subrequests_daily', 'subrequests', now, cfStaleAfterMs)` in `HostingMetricsService.getHostingReport()` and included `worker_subrequests_daily` in the report payload.

---

## 3. Regression Test & CI Command Results

### Executed After Final Edits
| Check | Command | Exit Code | Result |
|---|---|---|---|
| TypeScript check | `cd backend && pnpm typecheck` (`tsc -p tsconfig.json --noEmit && tsc -p tsconfig.test.json --noEmit`) | `0` | **PASS** (0 errors) |
| Node / SQLite Vitest suite | `cd backend && pnpm test` (`vitest run`) | `0` | **PASS** (**10 files, 53/53 tests passed**) |
| Workerd Vitest suite | `cd backend && pnpm test:workers` (`vitest run -c vitest.workers.config.ts`) | `1` | **NOT EXECUTED — blocked on host** (`Error: Unsupported platform: android arm64 LE` from `workerd@1.20260310.1`) |
| Wrangler dry-run deploy | `cd backend && pnpm exec wrangler deploy --dry-run --outdir dist` | `1` | **NOT EXECUTED — blocked on host** (`Error: Unsupported platform: android arm64 LE` from `workerd@1.20261207.1`) |

### Per-File Vitest Breakdown (`pnpm test` — 53/53 Passed)
- `tests/phase1b-correctness.test.ts` — **5 passed** (Tasks 1, 2, 3, 4, and 5 end-to-end)
- `tests/d1-write-budget-guard.test.ts` — **12 passed**
- `tests/phase22-hardening.test.ts` — **7 passed**
- `tests/routing-fallback.test.ts` — **6 passed**
- `tests/adapters.test.ts` — **6 passed**
- `tests/rate-limit-and-budget.test.ts` — **5 passed**
- `tests/crypto-security.test.ts` — **5 passed**
- `tests/phase23-regression.test.ts` — **4 passed**
- `tests/migrations.test.ts` — **2 passed**
- `tests/admin-crud.test.ts` — **1 passed**

---

## 4. API Compatibility Analysis (Flutter Stages 0–4)

Verified directly against `/projects/relaynest/mobile/lib/`:
- **`/admin/v1/session` & `/admin/v1/dashboard`:** Response envelopes preserved unchanged (`gateway_base_url`, `providers`, `keys`, `usage_today`, `recent_requests`, `hosting`, `alerts`). Additions (`providers[].last_failure_at`, `hosting.worker_subrequests_daily`) are strictly additive fields ignored cleanly by `ProviderSummary.tryParse` and `HostingSummary.tryParse` in `dashboard_data.dart`.
- **`POST /admin/v1/providers/:id/test` & `POST /admin/v1/credentials/:id/test`:** Preserve required keys `ok`, `latency_ms`, `message`, optional `credential_id` (provider test), and `credential` (credential test) expected by `ProviderConnectionTestData.tryParse` and `CredentialConnectionTestData.tryParse` in `provider_credential.dart`. New `supported`, `outcome`, `provider_status`, and `retry_after_seconds` fields are strictly additive.
- **`GET /admin/v1/providers` & `/admin/v1/providers/:id`:** Preserve all existing `ProviderDto` fields with additive `last_failure_at: number | null`.
- **`GET /admin/v1/usage/summary`, `/admin/v1/usage/events`, `/admin/v1/audit`, `/admin/v1/keys`:** Preserve `{ data: { group_by, source, coverage, items } }` and `{ data: { items, next_cursor } }`; composite `next_cursor` remains a `string | null` and numeric timestamp `?cursor=` remains accepted.
- **New endpoints (`GET /admin/v1/requests`, `PATCH /admin/v1/keys/:id`, `POST /admin/v1/providers/:id/reset-health`):** Purely additive routes under `/admin/v1`, protected by pre-auth IP rate limit -> `rna_` admin auth -> post-auth D1 rate limit middleware.

---

## 5. Remaining Risks & Environment Limitations

1. **Linux `workerd` CI Pending:** `pnpm test:workers` and `wrangler deploy --dry-run` could not execute on this Android ARM64 Termux host because `workerd` lacks an `android-arm64` native binary. These two checks must run in the `HAVENORA1/RelayNest` Linux (`ubuntu-latest`) GitHub Actions workflow after owner approval to push `fix/phase-1b-backend-correctness`.
2. **`usage_daily` UTC Day Granularity for `?since=`:** Because `usage_daily` aggregates metrics by UTC calendar date (`YYYY-MM-DD`) rather than per-attempt millisecond timestamps, `?since=<ms>` filters `group_by=day|provider|credential` inclusively from `utcDateString(sinceMs)` onward, whereas `group_by=model` filters `usage_events` by exact `created_at >= sinceMs`.
3. **Unindexed Tie-Breaker Sort on Keyset Queries:** Composite `(created_at < ? OR (created_at = ? AND id < ?))` works accurately within D1's existing `0001_init.sql` indexes without adding a migration (per Phase 1B restriction), though large multi-thousand-row tie bursts within the same millisecond scan same-millisecond rows under `created_at = ?`.

---

---

*Full unified `git diff` is available in `PHASE_1B_COMPLETION_REPORT.md` and `phase1b_857a37aa.patch`.*
