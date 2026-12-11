# RelayNest — Phase 1B Staging Verification Preflight Audit & Test Plan

- **Audit Date:** 2026-12-11
- **Audit Scope:** Strictly Read-Only Preflight Audit & Staging Test Plan (Zero source/config/migration/database/Cloudflare mutations)
- **Authoritative Backend Baseline:** `HAVENORA1/RelayNest` (`main` @ `05890f7f34627d567445b689896aa5eb5e1e4243`, merge of `9ee97ae00f7da6a6565ee96cb765abd502d3b3f0`)
- **Final Readiness Verdict:** **`NOT VERIFIED — INSUFFICIENT ACCESS`** *(Live Cloudflare staging state cannot be directly inspected from this read-only Android ARM64 Termux host; repository/config prerequisites are otherwise verified and ready for an authorized Linux GitHub Actions staging pre-check.)*

---

## 1. Executive Summary

| Audit Domain | Classification | Summary Finding |
|---|---|---|
| **A. Repository Baseline (`HAVENORA1/RelayNest`)** | **`VERIFIED`** | Local `main` & `origin/main` cleanly at `05890f7f34627d567445b689896aa5eb5e1e4243`; tree identical to approved `9ee97ae0`; CI Run `48766112247` PASS (`typecheck`, Node `53/53`, Workerd `4/4`, Wrangler dry-run); migrations `0001..0004`, `docs/00-master-spec.md`, and `HAVENORA1/Tikala` untouched; no `0005_accounts.sql`. |
| **B. Cloudflare Environment Inventory (`wrangler.toml` / Secrets)** | **`VERIFIED` (Config)** / **`NOT VERIFIED` (Live)** | Isolated `[env.staging]` bindings verified in `backend/wrangler.toml` (`relaynest-staging`, D1 `fa9d6e73-3dd8-401d-84df-969e2a84912e`, KV `da6b62e6f1d946bd95a5526730ad1541`, `RATE_LIMITER`). GitHub repo secrets `['CLOUDFLARE_ACCOUNT_ID', 'CLOUDFLARE_API_TOKEN']` present. **Live staging Worker/D1/KV runtime state: `NOT VERIFIED — Cloudflare access unavailable.`** |
| **C. D1 Migration State (`0001..0004`)** | **`VERIFIED` (Source)** / **`NOT VERIFIED` (Live Staging)** | Source `backend/migrations/` contains only `0001_init.sql` through `0004_d1_write_budget.sql` (`0005_accounts.sql` absent). Historical staging report (`Run 48744659575`) recorded `0004` applied earlier on `2026-12-11`, but **current live staging migration state is `NOT VERIFIED — Requires authorized staging inspection.`** |
| **D. D1 Write Budget Guard Readiness** | **`VERIFIED` (Code & Test Design)** | Guard code & `0004_d1_write_budget.sql` inspected. Staging defaults (`security.d1_write_guard_enabled = 'false'`, `plan.d1.rows_written_per_day = 100000`) require temporary non-destructive test settings + synthetic test date/cap so live Free Plan budget is never exhausted. |
| **E. Provider Integration Readiness** | **`VERIFIED` (Adapters)** / **`BLOCKED` (Missing Test Keys/Mock Endpoint)** | All 6 adapters (`OpenAICompatibleAdapter`, `OpenRouterAdapter`, `GroqAdapter`, `CerebrasAdapter`, `GeminiAdapter`, `GenericHttpAdapter`) verified in code. Live staging provider/classification tests cannot use HTTP/IP mocks because `ssrf.ts` enforces HTTPS + port 443 in `ENVIRONMENT="staging"`, and no staging provider credentials/sandbox keys are configured. |
| **F. Admin API Verification Readiness** | **`VERIFIED` (Code)** / **`BLOCKED` (Needs `05890f7f` Deployed to Staging)** | Phase 1B endpoints (`GET /requests`, `PATCH /keys/:id`, `POST /providers/:id/reset-health`, `?since=`, `(created_at, id)` cursors, `last_failure_at`, `worker_subrequests_daily`) are merged in `main`, **not yet deployed** to `relaynest-staging` (last deployed `3e516f7a`). Existing `.github/workflows/staging-verify.yml` does not cover Phase 1B and uses `RATE_LIMITER` `5/10s` pacing. |
| **G. Security & Isolation Review** | **`VERIFIED` (Isolation Rules Defined)** | Separate staging D1 (`fa9d6e73...`) and KV (`da6b62e6...`) isolate data from production placeholders (`00000000...`). Strict conditions identified for Cloudflare Free Plan shared quota, temporary admin token generation (`staging-verify.yml` overwrites secrets), and zero credential exposure. |

---

## 2. Verified Repository Baseline

| Check | Status | Observed Evidence |
|---|---|---|
| Repository & Branch | **`VERIFIED`** | `/data/user/0/ai.antigem/files/home/projects/relaynest-backend` on branch `main` tracking `https://github.com/HAVENORA1/RelayNest.git`. |
| Local & Remote `main` SHA | **`VERIFIED`** | Both `git rev-parse HEAD` and `git rev-parse origin/main` equal `05890f7f34627d567445b689896aa5eb5e1e4243` (merge of approved `9ee97ae00f7da6a6565ee96cb765abd502d3b3f0`, tree `69b49204a04f67dae25ae763f30657e475f7de9c`). |
| Phase 1B Changes Present | **`VERIFIED`** | `05890f7f` includes all 25 approved Phase 1B files (`23` modified files under `backend/src/`, `backend/tests/phase1b-correctness.test.ts`, `PHASE_1B_COMPLETION_REPORT.md`). |
| Main CI Run (`48766112247`) | **`VERIFIED`** | `push` on `main` (`05890f7f`), Job `149918132053`: `completed / success` (`pnpm typecheck` PASS, `pnpm test` `10 files / 53 passed`, `pnpm test:workers` `1 file / 4 passed`, `wrangler deploy --dry-run` PASS `592.31 KiB / gzip 112.19 KiB`). |
| Working Tree Cleanliness | **`VERIFIED`** | Zero diff against `05890f7f34627d567445b689896aa5eb5e1e4243` (`git diff --stat 05890f7f...` empty). Only untracked report `PHASE_1B_CI_VERIFICATION_REPORT.md` exists alongside newly created `PHASE_1B_STAGING_PREFLIGHT_AUDIT.md`. |
| Immutable Files & Dual Repo | **`VERIFIED`** | `docs/00-master-spec.md` SHA-256 unchanged (`cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef`); `HAVENORA1/Tikala` `main` untouched (`8e9979af99308d2d123fa9ed6cb1a96627a9fc31`). |

---

## 3. Cloudflare Environment Inventory

Source inspected: `backend/wrangler.toml`, `backend/.dev.vars.example`, `backend/src/types.ts`, `.github/workflows/staging-verify.yml`, GitHub API `actions/secrets` (names only).

| Resource / Binding | Classification | Configuration Value / Evidence |
|---|---|---|
| **Staging Worker Name** | **`VERIFIED` (Config)** | `relaynest-staging` (`[env.staging]`, `main = "src/index.ts"`, `compatibility_date = "2026-03-01"`). |
| **Staging URL (Historical)** | **`NOT VERIFIED`** *(Live check unavailable)* | Historical staging reports record `https://relaynest-staging.test33y.workers.dev`; **live status/deployed commit: `NOT VERIFIED — Cloudflare access unavailable.`** |
| **Production Bindings (`wrangler.toml` top-level)** | **`VERIFIED` (Placeholder Only)** | `name = "relaynest"`, `relaynest-db` (`database_id = "00000000-0000-0000-0000-000000000000"`), `KV` (`00000000000000000000000000000000`). Confirming non-collision with staging. |
| **Staging D1 Database (`DB`)** | **`VERIFIED` (Config)** | `database_name = "relaynest-db-staging"`, `database_id = "fa9d6e73-3dd8-401d-84df-969e2a84912e"`, `migrations_dir = "migrations"`. |
| **Staging KV Namespace (`KV`)** | **`VERIFIED` (Config)** | `id = "da6b62e6f1d946bd95a5526730ad1541"`. |
| **Staging Edge Rate Limiter (`RATE_LIMITER`)** | **`VERIFIED` (Config)** | `namespace_id = "1001"`, `simple = { limit = 5, period = 10 }` (5 requests per 10 seconds per pre-auth admin IP). |
| **Staging Cron Triggers** | **`VERIFIED` (Config)** | `[env.staging.triggers] crons = []` (cron disabled in staging; top-level prod has `"0 * * * *"`). |
| **Staging `[env.staging.vars]`** | **`VERIFIED` (Config)** | `ENVIRONMENT = "staging"` only. **`PUBLIC_BASE_URL` and `CF_ACCOUNT_ID` are NOT configured** in `[env.staging.vars]`. |
| **Required Worker Secrets (Names Only)** | **`VERIFIED` (Code Schema)** / **`NOT VERIFIED` (Live Secret Presence)** | Required: `OWNER_ADMIN_TOKEN_HASH` (64-char SHA-256 hex), `CREDENTIAL_ENCRYPTION_KEY` (32-byte base64 AES-256-GCM key). Optional: `CREDENTIAL_ENCRYPTION_KEY_V2`, `CREDENTIAL_ENCRYPTION_ACTIVE_VERSION`, `CF_ANALYTICS_TOKEN`, `CF_ACCOUNT_ID`, `PUBLIC_BASE_URL`. Live presence on `relaynest-staging`: **`NOT VERIFIED — Cloudflare access unavailable.`** |
| **GitHub Repository CI Secrets** | **`VERIFIED`** | Names present on `HAVENORA1/RelayNest`: `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN` (values never readable or printed). |
| **Local Host Cloudflare Access** | **`NOT VERIFIED`** | Local environment has zero `CLOUDFLARE_*`/`CF_*`/`WRANGLER_*` variables, and `wrangler` exits 1 (`Unsupported platform: android arm64 LE`). **Live Cloudflare access unavailable from this host.** |

---

## 4. D1 Migration State

| Item | Classification | Evidence / Notes |
|---|---|---|
| Source Migrations Present | **`VERIFIED`** | `0001_init.sql` (`14d9c653...`), `0002_seed_defaults.sql` (`1d9ea002...`), `0003_circuit_window.sql` (`cd1c9def...`), `0004_d1_write_budget.sql` (`eaf64620...`). |
| `0005_accounts.sql` Absence | **`VERIFIED`** | Confirmed absent; Account Architecture remains Design Only (`accountsSchemaActive` not activated). |
| Phase 1B Schema Requirements | **`VERIFIED`** | Phase 1B requires only `0001`–`0004` (`providers.last_failure_at` from `0003`, `d1_write_budget_daily` & `d1_write_reservations` from `0004`, `gateway_requests`/`usage_events`/`usage_daily`/`audit_events`/`gateway_clients`/`hosting_metrics` from `0001`). No new SQL migration is required for Phase 1B. |
| Staging D1 Applied History (`relaynest-db-staging`) | **`NOT VERIFIED`** | Historical staging report (`D1_WRITE_BUDGET_GUARD_VERIFICATION_REPORT.md`, Run `48744659575`) recorded `0001`–`0004` applied earlier (`2026-12-11`), **however live `wrangler d1 migrations list relaynest-db-staging --remote --env staging` could not be executed in this audit.** Status: **`NOT VERIFIED — Requires authorized staging inspection.`** |
| Stale `.github/workflows/staging-verify.yml` Note | **`VERIFIED`** | Existing `.github/workflows/staging-verify.yml` (line 32) step title still reads `"Apply D1 Migrations 0001, 0002, 0003"` and lines 281–282 delete `audit_events`, `gateway_clients`, `rate_limit_windows` without cleaning `d1_write_*` or `usage_*`. Must NOT be run unmodified for Phase 1B. |

---

## 5. D1 Write Budget Verification Plan

Code inspected: `backend/migrations/0004_d1_write_budget.sql`, `backend/src/services/write-budget.service.ts`, `backend/src/repositories/write-budget.repository.ts`, `backend/src/utils/tracked-d1.ts`, `backend/src/routes/gateway.routes.ts`.

### Operational Constraints on Staging
- Default `0002_seed_defaults.sql` sets `security.d1_write_guard_enabled = 'false'` and `plan.d1.rows_written_per_day = 100000` (account-wide Free Plan budget).
- `d1_write_budget_daily` keys rows by `utc_date` (`YYYY-MM-DD`). Testing `99.5%` exhaustion against **today's real `utc_date`** or burning `100,000` real D1 writes is **unsafe** because Cloudflare Free Plan's 100k limit is account-wide and would block gateway execution for the rest of the UTC day if left above threshold.
- **Safe Strategy:**
  - For repo/D1-level unit/staging probes (`WriteBudgetRepository`): use synthetic isolated `utc_date` values (`1999-12-10`, `2099-12-11`) and remove exact test IDs afterward.
  - For live HTTP Worker `/v1/chat/completions` tests against `relaynest-staging`: temporarily set `security.d1_write_guard_enabled = true` and temporarily lower `plan.d1` `rows_written_per_day` in `settings` (e.g., to `200`), run bounded low-volume tests (<100 physical writes total), verify `503` + `0` writes once `effectiveUsed >= floor(200 * 0.995) = 199`, and **immediately restore** `plan.d1` (`rows_written_per_day = 100000`), restore `security.d1_write_guard_enabled = false`, and delete staging test `d1_write_*` rows created during the probe.

### Verification Cases

| # | Case | Method / Safe Staging Scope | Expected Pass Criteria | Classification / Feasibility |
|---|---|---|---|---|
| D1-1 | Reservation & Reconciliation | Live `relaynest-staging` `/v1/chat/completions` with guard enabled + clean `utc_date`. | `beginGatewayReservation` creates `active` row in `d1_write_reservations` before rate-limit write (`gateway.routes.ts:70`), increments `reserved_writes`; `finally` reconciles `status='reconciled'`, releases `reserved_writes` to `0`, increments `observed_writes` & `estimated_writes`. | **Safe in staging** |
| D1-2 | Multi-Attempt Accounting | Trigger controlled fallback / 2-attempt upstream failure -> fallback via HTTPS 443 mock provider (`max_total_attempts = 3`). | Reconciled `observed_writes` / `estimated_writes` accurately capture all attempt `usage_events`, `usage_daily`, provider `recordFailureAtomic`, and `gateway_requests` writes (`Reserved` -> exact reconciliation delta). | **Safe w/ HTTPS 443 mock** |
| D1-3 | Heartbeat Lease Extension | Live SSE stream (`stream: true`, short test heartbeat interval or stream >= 5s via HTTPS mock SSE) checking `upgradeToStreaming` & `heartbeatReservation`. | Reservation transitions `is_streaming = 1`, `heartbeats_writes` increments by `2` per heartbeat, `expires_at` extends cleanly, stream completes `[DONE]`, single reconcile clears `reserved_writes`. | **Safe w/ HTTPS 443 mock SSE** |
| D1-4 | Abandoned Reservation Recovery | Seed expired `status='active'` (`expires_at <= now`) row in `d1_write_reservations` (simulating isolate termination without live SIGKILL) + trigger `CronService.recoverExpiredReservations()` / next gateway request opportunistic recovery. | Only `expires_at <= now` transitions to `recovered`; active leases (`expires_at > now`) untouched; concurrent recovery yields single winner; `reserved_writes` decremented cleanly. | **Safe in staging (simulated expiry)**; real isolate SIGKILL **`NOT TESTABLE` via HTTP** |
| D1-5 | Hard-Stop Behavior (`99.5%`) & `503` + Zero-Write Post-Stop | Temporarily lower `plan.d1.rows_written_per_day = 200` in staging `settings`, pre-seed today's `d1_write_budget_daily` row at `observed_writes = 199`, call `POST /v1/chat/completions`. | Returns HTTP `503` (`code: 'service_unavailable'`, `Retry-After` set to UTC midnight seconds). Post-call `d1_write_budget_daily`, `d1_write_reservations`, `rate_limit_windows`, `usage_events`, and `gateway_requests` show **0 new row writes**. | **Safe ONLY with synthetic low `plan.d1` cap + immediate restore** |
| D1-6 | Ambiguous Batch Failure Handling | Already verified via `tests/d1-write-budget-guard.test.ts` (48/48 -> 53/53) & CI Run `48766112247`; cannot deterministically inject mid-flight Cloudflare edge network drop inside live Worker without test harness. | Deterministic SQL/constraint errors add `0` writes; transport errors attribute minimal pessimistic writes without double-counting. | **`NOT SAFELY INJECTABLE` into live deployed Worker HTTP path** (covered by Node/unit suite & remote batch probe) |

---

## 6. Provider Integration Verification Matrix

Adapters verified in `backend/src/adapters/`:
- `OpenAICompatibleAdapter` (`openai_compatible`) — default OpenAI `/models` & `/chat/completions`
- `OpenRouterAdapter` (`openrouter`, resolved by `openrouter.ai` hostname or name) — `/key` test + pricing cost hint + header/API quota snapshots
- `GroqAdapter` (`groq`, resolved by `api.groq.com` or name) — duration `x-ratelimit-reset-*` header parsing + header quotas
- `CerebrasAdapter` (`cerebras`, resolved by `api.cerebras.ai` or name) — header quotas
- `GeminiAdapter` (`gemini`) — `/models` & `:generateContent` / `:streamGenerateContent`
- `GenericHttpAdapter` (`generic_http`) — template JSON path mapping (`metadata.generic_http`), non-streaming, unsupported `/test`

### Key Preflight Constraints
1. **SSRF Validation (`backend/src/utils/ssrf.ts:123-195`):** Because `ENVIRONMENT = "staging"` is NOT `'development'` or `'test'`, `validateProviderUrl()` **forbids** `http://`, IP literals, `localhost`, single-label hosts, and non-443 ports! Any staging mock upstream for deterministic `401/403`, `429`, `503`, timeout, or `network` failure tests **MUST** sit behind an **HTTPS port-443 public hostname** (e.g., an isolated owner-controlled mock Worker or allowed test subdomain) listed in `security.provider_host_allowlist` during the test.
2. **Real Providers vs Controlled HTTPS Mock:** Real `OpenRouter` / `Groq` / `Gemini` / `Cerebras` free-tier keys should be used for live happy-path (`200`), real invalid-key (`401/403`) if using a throwaway/revoked dummy key, and real SSE streaming; deterministic `429` + `Retry-After`, `503`, `504`/timeout, and redirect/5xx fallback are safer and reproducible against an owner-controlled HTTPS-443 mock endpoint.

### Safe Verification Matrix

| Provider / Scope | Scenario | Target Setup (Staging) | Expected Phase 1B & Runtime Result | Required Account / Permission |
|---|---|---|---|---|
| **OpenRouter (`openrouter.ai`)** | Successful chat + `/test` (`/key`) | Live free-tier key + free `:free` model | `POST /providers/:id/test` -> `ok: true, outcome: 'ok'`, quota snapshot saved; `/v1/chat/completions` -> `200`, `usage_daily` + `usage_events` recorded. | Free-tier OpenRouter API key (disposable test key only, never prod key). |
| **Groq (`api.groq.com/openai/v1`)** | Successful chat + SSE + rate-limit header parse | Live free-tier key + Groq model | `POST /providers/:id/test` -> `ok: true, outcome: 'ok'`; header quota snapshot parsed; `/v1/chat/completions` (JSON + SSE) -> `200`. | Free-tier Groq API key (disposable test key only). |
| **Gemini (`generativelanguage.googleapis.com/v1beta`)** | Successful chat + `/test` (`/models`) | Live free-tier Gemini API key | `POST /providers/:id/test` -> `ok: true, outcome: 'ok'`; `/v1/chat/completions` -> `200` translated cleanly. | Google AI Studio free-tier test API key. |
| **Cerebras (`api.cerebras.ai/v1`) / OpenAI-Compatible** | Successful `/test` (`/models`) + chat | Free-tier key or HTTPS-443 OpenAI mock | Verified `/models` connectivity (`outcome: 'ok'`, `health_status: 'healthy'`). | Free-tier Cerebras/compatible key OR HTTPS-443 mock. |
| **Generic HTTP (`generic_http`)** | Unsupported connection test (`Task 2`) | Staging `generic_http` provider (with & without credential + pre-set failures) | `POST /providers/:id/test` & `POST /credentials/:id/test` -> `200` `{ ok: false, supported: false, outcome: 'unsupported', latency_ms: 0 }`; **0** health/circuit/alert mutations; chat works when `metadata.generic_http` model is queried. | None (no real upstream needed for `/test`; HTTPS-443 mock for chat). |
| **Any Supported Adapter** | `401` / `403` Auth Failure (`Task 3`) | Synthetically bad/dummy `sk-invalid-test-...` key against OpenRouter/Groq/HTTPS-443 mock returning `401`/`403` | `outcome: 'auth_failed'`, `provider_status: 401/403`, `credential.health_status = 'invalid'`, critical `credential_invalid` alert created; excluded from routing eligibility. | Dummy invalid string (for real endpoints) or HTTPS-443 mock returning `401`/`403`. |
| **Any Supported Adapter** | `429` Rate Limit (`Task 3`) | HTTPS-443 mock returning `429` + `Retry-After: 45` | `outcome: 'rate_limited'`, `provider_status: 429`, `retry_after_seconds: 45`, `credential.health_status = 'cooldown'`, **NOT `'invalid'`**, `provider_rate_limited` warning alert. | HTTPS-443 mock returning HTTP `429`. |
| **Any Supported Adapter** | `503` Upstream Failure (`Task 3`) | HTTPS-443 mock returning `503` | `outcome: 'upstream_unavailable'`, `provider_status: 503`, `credential.health_status = 'degraded'`, **NOT `'invalid'`**, remains routing-eligible, zero `credential_invalid` alerts. | HTTPS-443 mock returning HTTP `503`. |
| **Any Supported Adapter** | Network Timeout (`Task 3`) | Provider `timeout_ms = 1000` + HTTPS-443 mock sleeping `3000ms` | `outcome: 'timeout'`, `credential.health_status = 'degraded'`, `last_error_code = 'provider_timeout'`, **NOT `'invalid'`**. | HTTPS-443 mock supporting delayed response. |
| **Any Supported Adapter** | Network Failure (`Task 3`) | Unresolvable allowlisted domain (e.g., `nonexistent.invalid` added transiently to allowlist) OR TLS/reset failure | `outcome: 'network_error'`, `credential.health_status = 'degraded'`, `last_error_code = 'network_error'`, **NOT `'invalid'`**. *(Verified previously in Run `48744659575` w/ `.invalid` domain).* | None (temporary allowlist entry, restored after test). |
| **Circuit Breaker & Fallback** | Consecutive Failures -> Circuit Open -> Fallback | Multi-provider fallback group: Priority 1 returns `503` (`threshold = 2`), Priority 2 succeeds `200` | Priority 1 increments `consecutive_failures`, sets `last_failure_at`; at threshold opens `circuit_open_until` (`cooldown`); request transparently falls back to Priority 2 (`attempts = 2`, `200` response). | HTTPS-443 mock (P1) + HTTPS-443 mock or sandbox key (P2). |

---

## 7. Admin API Verification Matrix

**Blocking Prerequisite (`B`):** Merged commit `05890f7f` must be deployed to `relaynest-staging` before running these live Admin API checks (currently `relaynest-staging` only ran older `3e516f7a`). Also staging `RATE_LIMITER` (`5 req / 10s`) requires test script pacing (`>= 2.2s` delay or batch window alignment between calls).

| # | Endpoint & Feature | Test Case | Expected Verified Result | Staging Support Status |
|---|---|---|---|---|
| A1 | `GET /admin/v1/usage/summary?since=` | Query `group_by=day`, `provider`, `credential`, `model` before/after seeded `usage_daily` & `usage_events` date boundaries. | `?since=` filters all 4 groupings accurately (`WHERE date >= utcDateString(since)` on `usage_daily`; `created_at >= since` on `usage_events`); preserves `{ group_by, source, coverage, items }`. | **Supported** once `05890f7f` deployed |
| A2 | `GET /admin/v1/usage/events` `(created_at, id)` Pagination | Insert >= 3 rows sharing exact `created_at` ms timestamp + paginate with `limit=2` using returned `next_cursor` until `null`. | Composite `<created_at>:<id>` cursor traverses every row cleanly: 0 skips, 0 duplicates, `next_cursor: null` at exact end, `422` on malformed cursor. | **Supported** once `05890f7f` deployed |
| A3 | `GET /admin/v1/audit` `(created_at, id)` Pagination | Trigger/seed >= 3 same-ms or sequential audit events + paginate `limit=2` with `next_cursor` + test legacy numeric `cursor`. | Zero skips/duplicates, `{ data: { items, next_cursor } }` preserved, `422` on bad cursor. | **Supported** once `05890f7f` deployed |
| A4 | `GET /admin/v1/requests` | Paginate `gateway_requests` (`limit=2`, `cursor`), test filters `?status=`, `?client_id=`, `?model=`, `?since=`, reject `?status=bogus` (`422`), confirm `/dashboard` `recent_requests` intact. | `{ data: { items, next_cursor } }` with both `request_id` & `id`; filters match exact rows; backward-compatible `/dashboard`. | **Supported** once `05890f7f` deployed |
| A5 | `PATCH /admin/v1/keys/:id` + Audit | Update `label`, `rate_limit_per_min` (value & `null`), `enabled: false` -> confirm `/v1/models` rejects (`401`), `enabled: true` -> restores (`200`); reject empty `{}` (`422`) & unknown ID (`404`); check `audit_events` for `key.update`. | `200` masked DTO (never exposes `key_hash`); `key.update` written to `audit_events`; gateway honors disable/re-enable immediately. | **Supported** once `05890f7f` deployed |
| A6 | Revoked Key Re-Enable Protection | `POST /admin/v1/keys/:id/revoke`, then `PATCH /admin/v1/keys/:id` with `{ enabled: true }`. | Returns HTTP `409 conflict` (`Revoked gateway API keys cannot be re-enabled`); `revoked_at` preserved; `/v1/models` stays `401`. | **Supported** once `05890f7f` deployed |
| A7 | Provider `last_failure_at` & `POST /admin/v1/providers/:id/reset-health` + Audit | Trigger failure on provider so `circuit_open_until > now`, `consecutive_failures > 0`, `last_failure_at != null` on `GET /providers/:id` & `/dashboard`; call `POST /providers/:id/reset-health`. | Returns `200` with `health_status: 'unknown'`, `consecutive_failures: 0`, `circuit_open_until: null`, `last_error_code: null`, `last_failure_at: null`; records `provider.reset_health` in `audit_events`; `404` for missing ID. | **Supported** once `05890f7f` deployed |
| A8 | Hosting `worker_subrequests_daily` | Check `GET /admin/v1/hosting` baseline (`unavailable` if analytics unconfigured); verify `worker_subrequests_daily` MetricEnvelope via temporary `hosting_metrics` row OR real `CF_ANALYTICS_TOKEN` + `CF_ACCOUNT_ID` `POST /hosting/refresh`. | Payload includes `worker_subrequests_daily: { value, unit: 'subrequests', source: 'cloudflare_api', status, coverage, ... }` alongside existing `worker_requests`, `worker_errors`, `worker_cpu_p50_us`. | **Conditional:** `analytics_configured` is `false` in `wrangler.toml` staging unless `CF_ANALYTICS_TOKEN` & `CF_ACCOUNT_ID` are set (else falls back to `'unavailable'` until seeded/configured). |

---

## 8. Security and Isolation Review

| Control | Classification | Findings & Conditions |
|---|---|---|
| **Staging vs Production Resource Isolation** | **`VERIFIED` (Config)** | `wrangler.toml` top-level `relaynest` (`00000000...` placeholders) is completely distinct from `[env.staging]` (`relaynest-staging`, `fa9d6e73...`, `da6b62e6...`). Every deployment & CLI command MUST pass `--env staging`. |
| **Production Credentials Protection** | **`VERIFIED` (Policy)** | Staging tests MUST NEVER import production keys, owner production admin tokens (`rna_`), or production provider API keys. Ephemeral staging admin token (`rna_...`) + ephemeral `CREDENTIAL_ENCRYPTION_KEY` generated per run and masked (`::add-mask::`). |
| **Credential & Secret Non-Disclosure** | **`VERIFIED`** | Admin key/credential DTOs mask secrets (`key_prefix`/`key_last4`, `key_fingerprint`); `audit.routes.ts` & `redact.ts` sanitize metadata; `staging` test scripts must assert response bodies/logs never leak decrypted secrets or plaintext `rn_` keys after initial creation. |
| **Authorized Ephemeral Test API Keys** | **`VERIFIED` (Process)** | All `rn_` gateway keys created during staging verification are scoped strictly to staging D1 (`relaynest-db-staging`) and explicitly revoked/deleted in `finally` cleanup. |
| **Blocker / Risk 1 — Existing `staging-verify.yml` Secret Overwrite** | **`VERIFIED` (Finding)** | Running `staging-verify.yml` overwrites `OWNER_ADMIN_TOKEN_HASH` and `CREDENTIAL_ENCRYPTION_KEY` on `relaynest-staging` with fresh random CI-scoped secrets. Any manual owner verification against `relaynest-staging` afterwards would need owner-reapplied persistent staging secrets, OR tests must execute end-to-end inside that authorized CI workflow using its masked ephemeral token. |
| **Blocker / Risk 2 — Shared Account-Wide Free Plan Quota** | **`VERIFIED` (Risk)** | Cloudflare Workers (`100k/day`) & D1 (`100k rows_written/day`) Free Plan quotas are account-wide. Staging tests must stay tightly bounded (<200 requests / <500 writes total) and clean synthetic caps immediately. |

---

## 9. Missing Information and Access Requirements

Before executing Phase 1B Staging Verification, the following access/inputs are required:
1. **Live Cloudflare Staging Inspection Access (Currently Missing Locally):**
   - Execute `wrangler d1 migrations list relaynest-db-staging --remote --env staging`, inspect `wrangler deployments list --name relaynest-staging`, and inspect Worker secret names (`wrangler secret list --env staging`) via an **authorized GitHub Actions Linux workflow** using the existing repo secrets `CLOUDFLARE_API_TOKEN` & `CLOUDFLARE_ACCOUNT_ID`.
2. **Owner Authorization to Deploy Merged `main` (`05890f7f`) to `relaynest-staging` Only:**
   - Explicit owner approval is needed because `relaynest-staging` currently does not run `05890f7f`, and `staging-verify.yml` overwrites staging secrets (`OWNER_ADMIN_TOKEN_HASH`, `CREDENTIAL_ENCRYPTION_KEY`).
3. **Optional Upstream Test Targets (Depending on Scope of Area E):**
   - Either disposable **sandbox / free-tier provider API keys** (`OpenRouter`, `Groq`, `Gemini`, `Cerebras`) supplied strictly as masked GitHub Actions staging secrets (never committed), **AND/OR** an owner-approved **HTTPS port-443 test mock URL** (for deterministic `429`/`503`/timeout/circuit-breaker/SSE tests without failing `ssrf.ts` rules in `ENVIRONMENT="staging"`).
4. **Optional Analytics Verification Inputs:**
   - Confirmation of whether `CF_ANALYTICS_TOKEN` (`Account Analytics:Read`) is supplied to staging for live `POST /admin/v1/hosting/refresh`, or whether synthetic `hosting_metrics` row verification suffices for `worker_subrequests_daily`.

---

## 10. Blockers and Risks

1. **BLOCKER (Audit-Time Access):** Cloudflare staging API / Wrangler CLI cannot execute from this Android ARM64 Termux workspace (`NO_LOCAL_CF_ENV_VARS` + `workerd` `android arm64 LE` unsupported). Live `relaynest-db-staging` migration table and `relaynest-staging` deployed state remain **`NOT VERIFIED`**.
2. **BLOCKER (Pre-Execution Code State on Staging):** `relaynest-staging` has NOT yet been deployed from `main` @ `05890f7f` (no Phase 1B deployment authorized yet). Running HTTP tests today would hit stale pre-Phase-1B code.
3. **RISK (`RATE_LIMITER = 5 / 10s` in `wrangler.toml`):** Without intentional request pacing or burst handling in the test runner, normal sequential Admin API tests will trigger `429 rate_limited`.
4. **RISK (`staging-verify.yml` Legacy State & Partial Cleanup):** Current `.github/workflows/staging-verify.yml` on `main` does not cover `0004` guard or Phase 1B fixes, overwrites staging Worker secrets with ephemeral values, and uses broad cleanup (`DELETE FROM audit_events; DELETE FROM gateway_clients; DELETE FROM rate_limit_windows;`). A dedicated, id-scoped temporary Phase 1B verification script/workflow (cleaned up before finishing, just like `d370a9b6`) is required.
5. **RISK (`ssrf.ts` in `ENVIRONMENT="staging"`):** Mock servers using plain HTTP, IP literals, localhost, or custom ports are rejected cleanly with `422` (`base_url`). All controlled error mocks must use HTTPS on port 443.

---

## 11. Staging Test Execution Plan (For Future Authorized Run)

When explicitly authorized by the owner, execute in strict order:
1. **Step 1 — Pre-Flight Read-Only Inspection (GitHub Actions Linux Runner):**
   - Run `wrangler d1 migrations list relaynest-db-staging --remote --env staging` -> confirm `0001`–`0004` applied (`No migrations to apply!`, no `0005_accounts.sql`).
   - Snapshot pre-test row counts (`providers`, `credentials`, `fallback_groups`, `models`, `gateway_clients`, `usage_events`, `usage_daily`, `gateway_requests`, `audit_events`, `alert_events`, `hosting_metrics`, `d1_write_budget_daily`, `d1_write_reservations`, `settings`).
   - Double-check D1 database UUID == `fa9d6e73-3dd8-401d-84df-969e2a84912e` (`relaynest-db-staging`).
2. **Step 2 — Isolated Staging Worker Deploy (`05890f7f`):**
   - Deploy `main` (`05890f7f`) using `--env staging` (`relaynest-staging`), setting masked ephemeral `OWNER_ADMIN_TOKEN_HASH` and `CREDENTIAL_ENCRYPTION_KEY` (only `--env staging`, never production!).
3. **Step 3 — Phase 1B Admin API & Pagination Verification (Paced `< 5 req / 10s`):**
   - Verify `/health` (`200`), `/admin/v1/session` (`200`).
   - Run Admin API Matrix (`A1`–`A8`): `PATCH /keys/:id` + revoked-key `409` guard, `generic_http` non-mutating `/test`, `POST /providers/:id/reset-health`, `last_failure_at`, composite `(created_at, id)` tie pagination on `/usage/events` & `/audit`, `GET /requests` + filters, `?since=` on all 4 `/usage/summary` groupings, `worker_subrequests_daily`.
4. **Step 4 — Provider Classification & Fallback Matrix (`E`):**
   - Run `401/403`, `429` (`Retry-After`), `503`, `timeout`, and `network_error` tests against HTTPS-443 controlled mock / disposable sandbox keys (asserting `credential.health_status` transitions & zero false `credential_invalid` alerts), plus multi-provider circuit-open fallback.
5. **Step 5 — D1 Write Budget Guard Safe Verification (`D1-1`..`D1-5`):**
   - Enable `security.d1_write_guard_enabled = true`, lower test `plan.d1.rows_written_per_day` transiently to `200`, verify reservation/reconcile, multi-attempt attribution, SSE heartbeat extension, expired lease recovery (`1999-12-10` synthetic UTC date or tagged rows), and `99.5%` hard-stop `503` with `0` writes.
6. **Step 6 — Strict ID-Scoped Cleanup & Verification Report.**

---

## 12. Cleanup and Rollback Plan

1. **ID-Scoped Data Cleanup (`finally` block, even on test failure):**
   - Delete **only** exact tracked test IDs created by the run (never broad `DELETE FROM ...` without `WHERE id IN (...)` unless staging DB was verified empty pre-run!):
     - Models (`models`), Fallback Groups (`fallback_groups`), Credentials (`credentials`), Providers (`providers`), Alerts (`alert_events`), Usage Events (`usage_events`), Gateway Requests (`gateway_requests`), Audit Events (`audit_events`), Hosting Metrics (`hosting_metrics`), Reservations (`d1_write_reservations`).
     - Delete/revoke temporary `gateway_clients` IDs and synthetic `usage_daily` / `d1_write_budget_daily` (`1999-12-10` / test date cleanup).
   - Delete `models:public:v1` / temporary staging KV keys and restore modified `settings` (`security.d1_write_guard_enabled = false`, `security.provider_host_allowlist = []`, `plan.d1` `rows_written_per_day = 100000`, rate-limit defaults `60` / `120`).
2. **Secret & Workflow Hygiene:**
   - Remove any temporary Phase 1B staging CI workflow/script before finalizing branch/repo state (keep `main` clean).
   - Ensure no disposable third-party provider secrets remain in `relaynest-db-staging` or GitHub Actions secrets once staging ends.
3. **Worker Rollback (if needed):**
   - Because `relaynest-staging` is strictly isolated from `relaynest` production, rollback is non-destructive: `wrangler rollback --env staging` (or re-deploy prior verified commit `857a37aa`) without affecting production or D1 schema (migrations `0001`–`0004` already match both).

---

## 13. Final Readiness Verdict

**Verdict:** **`NOT VERIFIED — INSUFFICIENT ACCESS`**

**Rationale:**
While the merged Phase 1B backend repository state (`05890f7f34627d567445b689896aa5eb5e1e4243`), CI verification (`48766112247`), and static `[env.staging]` Wrangler configuration are all **`VERIFIED`**, actual live Cloudflare staging readiness cannot be marked `READY` without direct access to Cloudflare:
1. Local Wrangler/Cloudflare API access is unavailable (`NO_LOCAL_CF_ENV_VARS` and `android arm64 LE` `workerd` platform restriction), leaving live `relaynest-db-staging` migrations (`0001`–`0004`), live `relaynest-staging` Worker revision (`3e516f7a` vs `05890f7f`), and live Worker secret status **`NOT VERIFIED`**.
2. Even once live staging access via GitHub Actions is authorized, Phase 1B HTTP verification cannot execute immediately as-is until: (a) `05890f7f` is deployed to `relaynest-staging`, (b) staging `RATE_LIMITER` (`5 / 10s`) pacing and `security.d1_write_guard_enabled` toggling are handled by a Phase 1B-aware verification harness, and (c) HTTPS port-443 mock endpoint(s) and/or disposable free-tier test keys are provided for Area E provider tests.

### Exact Approvals & Inputs Required Before Any Staging Execution
1. Explicit owner authorization to run an isolated GitHub Actions **read-only inspection + staging deploy (`--env staging` only)** of `main` (`05890f7f`) onto `relaynest-staging`.
2. Explicit owner approval of the ephemeral staging secret policy (confirming overwriting `relaynest-staging` `OWNER_ADMIN_TOKEN_HASH` & `CREDENTIAL_ENCRYPTION_KEY` for the duration of CI staging verification is acceptable).
3. Explicit owner choice for Area E & Hosting analytics testing:
   - Whether to configure disposable staging sandbox keys (`OpenRouter` / `Groq` / `Gemini`) and/or an owner-controlled HTTPS-443 mock endpoint in `security.provider_host_allowlist`.
   - Whether to test `POST /admin/v1/hosting/refresh` live (providing `CF_ANALYTICS_TOKEN`) or validate `worker_subrequests_daily` readback via transient staging `hosting_metrics` row seeding.
