# RelayNest — Phase 3 Step 1: Repository Inspection

- **Project:** RelayNest ("One Gateway. Multiple AI Providers. Full Control.")
- **Date:** 2026-12-10
- **Scope:** Strictly read-only inspection of repository, architecture, authentication, and database/data model prior to Phase 3 Flutter development.
- **Target Approved Commit:** `67a99b8b81f90b216b7928f7f19e963e81f54e03` (`HAVENORA1/RelayNest`)
- **Pre-Stage-5 Forward Design & Phase 0 Alignment Note (`2026-12-11`):** This historical report inspected the `67a99b8b...` baseline (`0001`–`0003`). Committed `HAVENORA1/RelayNest` `main` has since advanced to `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca` adding `0004_d1_write_budget.sql` (`d1_write_budget_daily` + `d1_write_reservations` + `d1-write-accounting.ts`). Planned post-Phase-1B Account Architecture evolution (`0005_accounts.sql`, renumbered from `0004_accounts.sql`, **`DESIGN ONLY — NOT CREATED`**) is specified in `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (**Revision 6 + Phase 0 Reconciliation**), queued in Phase 2A before Flutter Stages 5–7.
- **Workspace Audited:** `/data/user/0/ai.antigem/files/home/projects/relaynest`

---

## 1. Repository & Workspace Integrity Verification

| Check | Status | Evidence |
|---|---|---|
| Local git commit vs approved Phase 2 commit | **PARTIALLY VERIFIED** | Local `.git/HEAD` points to Phase 1 base commit `26c1a13749f055b15618463d35e4db8e4fb3a3e1` on branch `master` with no configured `git remote`, while Phase 2 files exist in the working tree as modified/untracked files. Querying GitHub commit `67a99b8b81f90b216b7928f7f19e963e81f54e03` (`tree: 9923f1e9434771f51dbf33f25a5503705c82b879`) confirms `backend/` (`e323d7a4...`), `.github/` (`2bde4fb6...`), `docs/` (`c7de5a27...`), `.gitignore` (`b85c515f...`), and root reports match local files. |
| Byte-for-byte SHA-256 check across `backend/` & `.github/` | **VERIFIED** | Executed `sha256sum -c` from `RELAYNEST_COMMIT_INTEGRITY_VERIFICATION.md` against all 113 files in `backend/` and `.github/`: **113/113 `OK`**. |
| Root document blob OID parity with `67a99b8` | **VERIFIED** | `git hash-object` on `PROGRESS.md` (`d48ac2f2...`), `README.md` (`f21a2729...`), `.gitignore` (`b85c515f...`), `RELAYNEST_COMMIT_INTEGRITY_VERIFICATION.md` (`9fb87c3b...`), `RELAYNEST_PHASE_2_FINAL_VERIFICATION_REPORT.md` (`30f14508...`), and `RELAYNEST_CLOUDFLARE_STAGING_VERIFICATION_REPORT.md` (`0fb194cc...`) match GitHub tree `9923f1e9...`. |
| Master spec immutability (`docs/00-master-spec.md`) | **VERIFIED** | `sha256sum docs/00-master-spec.md` = `cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef` (matches `PROGRESS.md:173`). |
| Local backend typecheck & Node test suite | **VERIFIED** | Executed `pnpm typecheck && pnpm test` in `backend/` on 2026-12-10 (`Node v26.13.1`, `pnpm 12.22.0`): `tsc` exited `0`; Vitest passed **8/8 files, 36/36 tests** in `8.05s` using in-memory `SqliteD1Database` (`node:sqlite`), `MemoryKVNamespace`, and `MockFetchController`. |
| `workerd` runtime tests (`pnpm test:workers`) | **NOT VERIFIED locally** | Blocked on `android arm64 LE` (`PROGRESS.md:161`; `backend/pnpm-workspace.yaml:4-7` sets `workerd: false`). Documented as passing in Linux GitHub Actions Run `48477236600` (`1/1` file, `3/3` tests) in `RELAYNEST_PHASE_2_FINAL_VERIFICATION_REPORT.md:22`. |
| Live Cloudflare staging (D1, KV, `RATE_LIMITER`) | **NOT VERIFIED locally** | Documented as passing on isolated `[env.staging]` (`relaynest-staging.test33y.workers.dev`) in Run `48476748448` (`RELAYNEST_CLOUDFLARE_STAGING_VERIFICATION_REPORT.md:33-39`). Production deployment in `backend/wrangler.toml:13-27` still has placeholder IDs and is **NOT IMPLEMENTED / NOT DEPLOYED**. |
| Live upstream AI providers (`OpenRouter`, `Groq`, `Gemini`, `Cerebras`) | **NOT VERIFIED** | Real third-party API keys are withheld until Phase 3 (`RELAYNEST_CLOUDFLARE_STAGING_VERIFICATION_REPORT.md:40,90`). All adapter tests run against mocked fixtures in `backend/tests/fixtures/providers/`. |
| Flutter / Dart mobile workspace (`mobile/`) | **NOT IMPLEMENTED** | `mobile/` directory does not exist; `flutter` and `dart` binaries are not installed in this environment (`PROGRESS.md:169`; `which flutter dart` returned nothing). |

---

## 2. Repository Structure & File Inventory

### 2.1 Top-Level Layout
- **Documentation & specs:** `README.md`, `PROGRESS.md`, `HANDOFF.md`, `PROJECT_CONTEXT.md`, `MIGRATION_GUIDE.md`, `NEXT_AGENT_PROMPT.md`, `FILE_MANIFEST.md`, `SHA256SUMS`, `docs/00-master-spec.md` through `docs/10-roadmap.md`, plus Phase 2 reports (`RELAYNEST_*.md`) and historical review packages (`RelayNest_*.zip`).
  - *Note (`PARTIALLY VERIFIED`)*: `README.md:11-25,71` still contains stale Phase 1 text claiming Phase 2 has not started, whereas `PROGRESS.md:3-17` and `backend/README.md:5` reflect the completed Phase 2 backend.
- **CI workflows (`.github/workflows/`):**
  - `.github/workflows/backend-ci.yml`: Runs `pnpm install --frozen-lockfile`, `pnpm typecheck`, `pnpm test`, `pnpm test:workers`, and `wrangler deploy --dry-run --outdir dist` on `ubuntu-latest` (`Node 22`, `pnpm 12.22.0`).
  - `.github/workflows/staging-verify.yml`: Manual `workflow_dispatch` verifying D1 migrations, `UPDATE RETURNING`, FK enforcement, ephemeral staging secrets, `RATE_LIMITER`, `db.batch()` rollback, and KV read/write/delete.
  - No Flutter/Android workflow exists yet (**NOT IMPLEMENTED**).
- **Backend (`backend/`):**
  - Entry & DI: `backend/src/index.ts`, `backend/src/container.ts`, `backend/src/types.ts`
  - Middleware (6 files): `backend/src/middleware/{request-id,cors,error,auth,rate-limit,validation}.middleware.ts`
  - Schemas (2 files): `backend/src/schemas/{gateway,admin}.schema.ts`
  - Routes (18 files): `health.routes.ts`, `models.routes.ts`, `gateway.routes.ts`, and 15 files under `backend/src/routes/admin/` (`session`, `dashboard`, `providers`, `credentials`, `groups`, `models`, `keys`, `routing`, `usage`, `hosting`, `alerts`, `settings`, `backup`, `audit`, `diagnostics`)
  - Repositories (11 files): `alerts`, `audit`, `credentials`, `fallback-groups`, `keys`, `models`, `providers`, `rate-limit`, `routing`, `settings`, `usage`
  - Services (21 files): `alerts`, `audit`, `auth`, `backup`, `cache`, `credential`, `cron`, `encryption`, `execution`, `fallback-group`, `fallback`, `gateway-key`, `health`, `hosting-metrics`, `model`, `provider`, `quota`, `rate-limit`, `routing`, `settings`, `usage`
  - Adapters (10 files): `adapter.interface.ts`, `index.ts`, `normalize.ts`, `streaming.ts`, `openai-compatible.adapter.ts`, `openrouter.adapter.ts`, `groq.adapter.ts`, `cerebras.adapter.ts`, `gemini.adapter.ts`, `generic-http.adapter.ts`
  - Utilities (7 files): `crypto.ts`, `errors.ts`, `public-suffix.ts`, `redact.ts`, `ssrf.ts`, `time.ts`, `tokens.ts`
  - Migrations (3 files): `0001_init.sql`, `0002_seed_defaults.sql`, `0003_circuit_window.sql`
  - Tests: 8 Node Vitest files (`backend/tests/*.test.ts`), 1 Workerd Vitest file (`backend/tests/workers/workerd-smoke.test.ts`), 5 test helpers (`tests/helpers/*`), 6 mock provider fixtures (`tests/fixtures/providers/*.json`).

---

## 3. Backend Architecture & Implemented Functionality

### 3.1 Runtime, Dependencies & Configuration (`VERIFIED`)
- **Stack (`backend/package.json:13-23`, `backend/pnpm-lock.yaml:8-15`):** Runtime dependencies are strictly `hono` (`4.13.24`) and `zod` (`3.25.76`); devDependencies are `typescript` (`^5.9.3`), `vitest` (`^3.2.4`, installed `3.2.7`), `wrangler` (`^4.172.1`), `@cloudflare/vitest-pool-workers` (`^0.12.21`), `@cloudflare/workers-types`.
- **Wrangler config (`backend/wrangler.toml:1-54`):**
  - `main = "src/index.ts"`, `compatibility_date = "2026-03-01"`.
  - `[vars]` sets `ENVIRONMENT = "production"`. `PUBLIC_BASE_URL` and `CF_ACCOUNT_ID` are commented placeholders (`lines 7-10`).
  - Production `DB` (`database_id = "00000000-0000-0000-0000-000000000000"`) and `KV` (`id = "00000000000000000000000000000000"`) are **unprovisioned placeholders** (`lines 13-21`).
  - Production `[[ratelimits]]` (`RATE_LIMITER`, `limit = 300, period = 60`) is **commented out** (`lines 24-27`).
  - `[triggers] crons = ["0 * * * *"]` enables hourly maintenance (`line 30`).
  - `[env.staging]` binds real staging resources (`relaynest-db-staging`, `relaynest-kv-staging`, `RATE_LIMITER` `limit = 5, period = 10`, `crons = []`) (`lines 32-54`).
- **Environment & Secrets (`backend/src/types.ts:5-17`, `backend/.dev.vars.example:1-19`):**
  - Required secrets: `CREDENTIAL_ENCRYPTION_KEY` (32-byte base64), `OWNER_ADMIN_TOKEN_HASH` (64-char hex SHA-256).
  - Optional secrets/vars: `CREDENTIAL_ENCRYPTION_KEY_V2`, `CREDENTIAL_ENCRYPTION_ACTIVE_VERSION`, `CF_ANALYTICS_TOKEN`, `CF_ACCOUNT_ID`, `ENVIRONMENT`, `PUBLIC_BASE_URL`, `RATE_LIMITER`.

### 3.2 Request Pipeline & Middleware (`VERIFIED`)
Constructed in `backend/src/index.ts:41-97`:
1. **`requestIdMiddleware` (`src/middleware/request-id.middleware.ts:8-17`):** Assigns `req_<uuid>`, records `requestStartMs`, echoes `x-request-id` header on all responses.
2. **`corsMiddleware` (`src/middleware/cors.middleware.ts:9-23`):** Strict deny-by-default CORS; rejects `OPTIONS` preflight with `403 forbidden` and emits zero `Access-Control-Allow-*` headers. Native Android clients work directly; browser clients/Flutter Web are blocked.
3. **`handleAppError` & `notFound` (`src/middleware/error.middleware.ts:9-47`, `src/index.ts:83-94`):** Normalizes `RelayNestError` and unhandled exceptions into `{ error: { code, message, type, param, retryable, request_id, ... } }`, attaches `x-request-id`, `x-ratelimit-*` (when present), and `retry-after` (when set), without leaking secrets or stack traces.
4. **Public health (`src/routes/health.routes.ts:12-21`):** `GET /health` and `GET /v1/health` run `SELECT 1 AS ok` against D1 with **0 D1 writes**, returning `200` (`status: "ok"`) or `503` (`status: "degraded"`).
5. **Gateway routes (`/v1/models`, `/v1/chat/completions`):**
   - Authenticate via `createGatewayAuthMiddleware()` (`rn_` Bearer token -> SHA-256 lookup in `gateway_clients`, `0` D1 writes on `401`).
   - `/v1/chat/completions` then enforces `createGatewayRateLimitMiddleware()` (`gw:<client_id>` and optional `gw_daily:<client_id>` atomic D1 fixed-window UPSERT, failing closed `503` if D1 unavailable) BEFORE body-size guard (`readBoundedJsonBody` streaming byte counter) and Zod schema validation (`validateChatCompletionBody`).
   - Any post-limiter error (`413`, `400`, `404`, `503`, `502`, `504`) records exactly 1 `gateway_requests` ledger row best-effort (`src/routes/gateway.routes.ts:69-80`, `src/services/execution.service.ts:841-852`).
6. **Admin routes (`/admin/v1/*`, `src/index.ts:60-81`):**
   - Middleware order: `createPreAuthAdminRateLimitMiddleware` (`0` D1 writes) -> `createAdminAuthMiddleware` (`0` D1 reads/writes) -> `createPostAuthAdminRateLimitMiddleware` (`1` D1 write for `admin:global`, fail closed `503`).
   - All write handlers emit safe `audit_events` (`src/services/audit.service.ts:8-34`) with recursive token/header redaction (`src/utils/redact.ts:28-48`).

### 3.3 Provider Adapters (`VERIFIED` in unit tests; live calls `NOT VERIFIED`)
Resolved in `backend/src/adapters/index.ts:17-38` via `resolveAdapter(adapterType, baseUrl, providerName)`:
- `OpenAICompatibleAdapter` (`src/adapters/openai-compatible.adapter.ts`): `POST /chat/completions`, `GET /models`, `Bearer` or configured auth, all 8 optional v1 params (`temperature`, `top_p`, `max_tokens`, `stop`, `presence_penalty`, `frequency_penalty`, `seed`, `user`), SSE translation, omits `usage` when upstream omits it.
- `OpenRouterAdapter` (`src/adapters/openrouter.adapter.ts`): Matched when `baseUrl` includes `openrouter.ai` or `name` includes `openrouter`. Overrides `testConnection()` to `GET /key` (extracting `data.limit` / `data.limit_remaining` as `provider_api` quota), parses `x-ratelimit-*` headers, and infers `free`/`paid` cost hints from `/models` `pricing`.
- `GroqAdapter` (`src/adapters/groq.adapter.ts`): Matched on `api.groq.com` / `groq`. Parses Go duration strings (`2m30s`, `45s`, `1m15s`, `500ms`) from `x-ratelimit-reset-requests` / `x-ratelimit-reset-tokens` into quota snapshots and `429` `retryAfterSeconds`.
- `CerebrasAdapter` (`src/adapters/cerebras.adapter.ts`): Matched on `api.cerebras.ai` / `cerebras`. Extracts `x-ratelimit-*-requests-day` and `x-ratelimit-*-tokens-minute` headers.
- `GeminiAdapter` (`src/adapters/gemini.adapter.ts`): `adapter_type = 'gemini'`. Maps `systemInstruction`, merges consecutive same-role turns into `user`/`model` `contents`, maps `generationConfig`, supports `:generateContent` and `:streamGenerateContent?alt=sse`, strips `models/` on `GET /models`, and disables unsupported params (`presence_penalty`, `frequency_penalty`, `seed`, `user`).
- `GenericHttpAdapter` (`src/adapters/generic-http.adapter.ts`): `adapter_type = 'generic_http'`. Requires validated `metadata.generic_http` template/path mapping (`GenericHttpMappingSchema`, `src/schemas/admin.schema.ts:163-193`), blocks prototype pollution keys (`__proto__`, `constructor`, `prototype`), `streaming = false`, no `listRemoteModels()`, and `testConnection()` always returns `ok: false`.

### 3.4 Routing, Fallback, Timeouts & Streaming (`VERIFIED`)
Implemented in `RoutingService` (`src/services/routing.service.ts`), `FallbackService` (`src/services/fallback.service.ts`), and `ExecutionService` (`src/services/execution.service.ts`):
- **Group resolution & exact error precedence (`routing.service.ts:186-369`):**
  1. `auto` requires `auto_routing_enabled = 1` (else `400 auto_routing_disabled`); named model requires enabled `fallback_groups.public_id` (else `404 model_not_found`). Enabled group with 0 enabled members returns `503 no_provider_available`.
  2. Two-layer compatibility (`adapter.capabilities` ∩ `models.capabilities_json` + `max_output_tokens >= max_tokens` + `group.required_capabilities_json` floor) runs across **all** enabled members before `free_only` (`400 streaming_not_supported` or `400 no_compatible_candidate` with `missing_features`).
  3. `free_only = 1` filters strictly to `cost_class === 'free'` (excluding `paid` and `unknown`), else `503 no_provider_available` with `reason: "free_only"`.
  4. Transient provider circuit (`circuit_open_until > now`), `invalid` credentials, and cooling credentials (`cooldown_until > now`) are excluded, else `503 no_provider_available` with `retry_after_seconds`.
  5. `auto` deduplicates by `(provider_id, upstream_model_id, credential_id)` (`routing.service.ts:423-433`).
  6. Ordering strategies: `priority` (with per-provider LRU credential tie-break), `least_recently_used`, `least_observed_usage`, `round_robin` (`rotation_state` atomic increment).
- **Fallback & Circuit Breaker (`execution.service.ts:93-359`, `fallback.service.ts:50-147`, `providers.repository.ts:120-199`):**
  - Bounded by `max_total_attempts` (`1..5`), `max_per_provider_attempts` (`1..2`), and `providers.fallback_enabled = 1` for `attempts >= 1`.
  - Non-retryable upstream 4xx stops immediately (`502 provider_error`, `retryable: false`).
  - `401`/`403` marks credential `invalid`, alerts, and retries next candidate; if all attempts failed with auth errors -> `502 provider_auth_error`.
  - `429` cools credential via `Retry-After` / adapter reset header clamped `[5s, 86400s]` or exponential backoff `min(3600, clamp(cooldown_seconds * min(8, 2^(failures-1))))`.
  - Retryable outages/timeouts atomically update `providers.consecutive_failures` within `circuit_window_seconds` (`recordFailureAtomic` using `UPDATE ... RETURNING`) and double `circuit_cooldown_seconds` on half-open probe failure (capped at `3600s`).
- **Timeouts (`execution.service.ts:57-180,362-635`):**
  - Overall deadline = `min(policy.request_timeout_ms, verifiedPlatformRequestCap)`.
  - Per-attempt timeout = `min(provider.timeout_ms, remainingBudget)`.
  - `remainingBudget <= 0` -> `504 provider_timeout`; `0 < remainingBudget < min_attempt_budget_ms` stops retries and surfaces last normalized error (or `504` if `attempts === 0`).
- **Streaming (`execution.service.ts:362-647`, `src/adapters/streaming.ts:46-327`):**
  - Awaits first `reader.read()` before returning HTTP `200 text/event-stream`; pre-first-byte errors trigger fallback.
  - After first byte arrives, clears both pre-stream timers and enforces `gateway.stream_idle_timeout_ms` (`30s` default) and `min(stream_max_duration_ms, verifiedPlatformStreamCap)` (`10m` default).
  - Propagates downstream cancellation (`outWriter.closed`) and `requestSignal` abort to `reader.cancel()`.
  - Never switches providers mid-stream; emits normalized SSE error event (`encodeSseErrorEvent`) on timeout or malformed chunk and terminates cleanly without duplicate `[DONE]`.

### 3.5 Rate Limiting (`VERIFIED`)
- **Gateway per-key (`src/services/rate-limit.service.ts:118-216`, `src/repositories/rate-limit.repository.ts:8-30`):**
  - Runs once per authenticated request before validation (`gw:<client_id>` 60s window; optional `gw_daily:<client_id>` UTC day window).
  - Uses atomic `INSERT ... ON CONFLICT DO UPDATE ... WHERE count < ? RETURNING count`. Rejected calls return `429 rate_limited` + `Retry-After` + `X-RateLimit-*` without writing `gateway_requests`.
  - D1 failures fail closed (`503 service_unavailable`).
- **Admin pre-auth (`src/services/rate-limit.service.ts:23-109,222-275`):**
  - Zero D1 reads/writes. In `production`, extracts `CF-Connecting-IP` (`300/min`) or falls back to shared `admin_ip:unknown` (`30/min`), ignoring spoofable `x-forwarded-for`/`x-real-ip`.
  - Calls `env.RATE_LIMITER.limit()` if bound (failing open if absent/erroring), then checks `InMemoryIpLimiter` (bounded LRU `maxEntries = 2000`).
- **Admin post-auth (`src/services/rate-limit.service.ts:277-327`):**
  - Atomic D1 `admin:global` (`120/min` default), failing closed `503`.

### 3.6 Cron & Telemetry (`VERIFIED`)
- `CronService.runHourly()` (`src/services/cron.service.ts:24-124`) deletes expired `rate_limit_windows` (`WHERE expires_at < now`, preserving active `gw_daily:` rows), refreshes Cloudflare Analytics if `CF_ANALYTICS_TOKEN` & `CF_ACCOUNT_ID` exist (respecting `metrics.refresh_interval_seconds`), evaluates `hosting_threshold` alerts, and at UTC hour `0` runs retention deletes (`usage_events` 90d, `gateway_requests` 90d, `hosting_metrics` 30d keeping latest row per metric, `audit_events` 180d, resolved `alert_events` 90d, `quota_snapshots` 7d).
- `security.d1_write_guard_enabled` (`src/container.ts:105-136`, `src/services/quota.service.ts:21-24`): when enabled and estimated daily writes reach `>= 90%` of `plan.d1.rows_written_per_day`, raises emergency alert and sheds non-critical `quota_snapshots` writes.

---

## 4. Authentication & Security Analysis (Step 3)

| Capability | Status | Exact Implementation & File Citations |
|---|---|---|
| Owner Admin Authentication | **VERIFIED** | `AuthService.authenticateAdmin` (`src/services/auth.service.ts:62-95`) requires `Authorization: Bearer rna_...` (`length >= 16`), verifies `OWNER_ADMIN_TOKEN_HASH` matches `/^[0-9a-f]{64}$/` (else `503`), computes `sha256Hex(token)`, and compares via constant-time `constantTimeEqual` (`src/utils/crypto.ts:45-56`). Performs **0 D1 reads/writes**. |
| Gateway Client API Key Generation & Hashing | **VERIFIED** | `GatewayKeyService.create` & `rotate` (`src/services/gateway-key.service.ts:44-149`) generate `rn_` + 32 random bytes base64url (`generatePrefixedKey`, `src/utils/crypto.ts:58-62`), store only `sha256Hex`, `key_prefix` (7 chars), and `key_last4` in `gateway_clients`, returning plaintext **once**. |
| Gateway Key Validation | **VERIFIED** | `AuthService.authenticateGateway` (`src/services/auth.service.ts:15-56`) requires `Bearer rn_...` (`length >= 16`), hashes and queries `gateway_clients` by unique `key_hash`. Disabled (`enabled !== 1`) or revoked (`revoked_at !== null`) keys return `401 invalid_api_key`. |
| Token Separation (`rn_` vs `rna_`) | **VERIFIED** | Prefix check ensures `rn_` fails `401` on `/admin/v1/*` and `rna_` fails `401` on `/v1/*` (`tests/crypto-security.test.ts:139-155`). Neither is accepted via query string or cookies. |
| Provider Credential Encryption | **VERIFIED** | `EncryptionService` (`src/services/encryption.service.ts:5-57`) + `encryptAesGcm` / `decryptAesGcm` (`src/utils/crypto.ts:82-160`): AES-256-GCM with 12-byte random IV, AAD `relaynest:credential:<providerId>:<credentialId>`, versioned format `v<ver>.<iv>.<ct+tag>`, supports `v1` and `v2` env keys, strict 12-byte IV & >=16-byte tag verification. |
| SSRF & Header Guards | **VERIFIED** | `validateProviderUrl` & `validateExtraHeaders` (`src/utils/ssrf.ts:85-247`) + `public-suffix.ts` enforce HTTPS port `443` in prod, block embedded credentials, IPv4/IPv6/octal/hex/shortened IPs, `localhost`/`ip6-localhost`/`metadata.*`, single-label hosts, public-suffix wildcards (`*.co.uk`, `*.workers.dev`, etc.), forbidden headers, and redirects (`redirect: 'manual'`). **Known limit:** Workers `fetch()` cannot inspect post-DNS socket IPs against DNS rebinding (`ssrf.ts:79-83`). |
| User Registration (`POST /register`) | **NOT IMPLEMENTED** | Excluded by v1 design (`docs/00-master-spec.md:59,278`). Single-owner only. |
| User Login (`POST /login`) | **NOT IMPLEMENTED** | Excluded by v1 design (`docs/00-master-spec.md:59,279`). Flutter validates a pasted `rna_` token via `GET /admin/v1/session`. |
| Refresh Tokens & Session Expiration | **NOT IMPLEMENTED** | No JWTs, no refresh tokens, no expiring server-side sessions (`session.routes.ts:11-24`). Static `rna_` token remains valid until `OWNER_ADMIN_TOKEN_HASH` secret is rotated in Cloudflare. |
| Per-Device Admin Session Revocation | **NOT IMPLEMENTED** | Single shared `OWNER_ADMIN_TOKEN_HASH` Worker secret (`types.ts:11`); rotating it invalidates all admin clients simultaneously. |
| Secure Mobile Auth Readiness | **PARTIALLY VERIFIED** | Backend is ready for native Android HTTPS + `Bearer rna_` stored in `flutter_secure_storage` (`allowBackup=false`), verified on `workerd` and staging (`GET /admin/v1/session`). However, lacks token expiry/refresh, per-device session tracking, and browser CORS support (Flutter Web blocked `403`). |

---

## 5. Database & Data Model Analysis (Step 4)

### 5.1 Migrations Inventory (`VERIFIED`)
1. `backend/migrations/0001_init.sql` (272 lines): Creates **16 tables** and **25 indexes** (including unique indexes `ux_fallback_groups_public`, `ux_models_group_provider_upstream`, `ux_gateway_clients_hash`, and composite PKs on `rate_limit_windows` and `usage_daily`).
2. `backend/migrations/0002_seed_defaults.sql` (70 lines): Idempotent `INSERT OR IGNORE` seeding 1 active routing policy (`id = 'default'`, `free_only = 1`, `auto_routing_enabled = 1`, `selection_strategy = 'priority'`, `max_total_attempts = 3`, `max_per_provider_attempts = 1`, `request_timeout_ms = 60000`, `cooldown_seconds = 60`, `circuit_failure_threshold = 5`, `circuit_window_seconds = 300`, `circuit_cooldown_seconds = 300`) and **29 settings rows** (`alerts.thresholds`, 27 editable keys, `backup.schema_version = 1`).
3. `backend/migrations/0003_circuit_window.sql` (2 lines): `ALTER TABLE providers ADD COLUMN last_failure_at INTEGER;`.

### 5.2 Tables, Relationships & API Visibility

| Table | Primary Key & Relations | What Flutter Can Retrieve via Existing APIs |
|---|---|---|
| `providers` | `id` (`prv_...`). Parent of `credentials` & `models` (`ON DELETE CASCADE`). | Full list/detail via `GET /admin/v1/providers`, `GET /admin/v1/providers/:id`, and `GET /admin/v1/dashboard` (`ProviderDto` exposes all columns **except `last_failure_at`**). |
| `credentials` | `id` (`crd_...`). `provider_id -> providers(id) ON DELETE CASCADE`. | Masked metadata + `key_fingerprint` + `encryption_key_version` + health/cooldown via `GET /admin/v1/providers/:providerId/credentials` and `GET /admin/v1/dashboard`. `encrypted_secret` is **never** exposed. |
| `fallback_groups` | `id` (`grp_...`), unique `public_id`. Parent of `models` (`ON DELETE CASCADE`). | Full list via `GET /admin/v1/groups` & `/dashboard`; group + member list via `GET /admin/v1/groups/:id`. |
| `models` | `id` (`mdl_...`). `provider_id -> providers(id)`, `group_id -> fallback_groups(id)` (`ON DELETE CASCADE`). Unique `(group_id, provider_id, upstream_model_id)`. | Full list via `GET /admin/v1/models` (filterable by `provider_id`, `group_id`) & `/dashboard`, and members via `GET /admin/v1/groups/:id`. |
| `routing_policies` | `id` (`'default'`). Standalone active policy (`is_active = 1`). | Active policy DTO via `GET /admin/v1/routing` & `/dashboard`. |
| `gateway_clients` | `id` (`key_...`), unique `key_hash`. Soft-referenced by `gateway_requests` and `usage_events`. | Masked DTO (`key_prefix`, `key_last4`, `label`, `enabled`, `rate_limit_per_min`, timestamps) via `GET /admin/v1/keys` & `/dashboard`. Plaintext `key` only once on `POST /keys` & `POST /keys/:id/rotate`. `key_hash` is **never** exposed. |
| `gateway_requests` | `id` (`req_...`). Soft `client_id` reference. | **Limited:** Today's total count (`usage_today.gateway_requests`) and **latest 10 rows only** (`recent_requests` in `GET /admin/v1/dashboard`). **No paginated request-history endpoint exists.** |
| `usage_events` | `id` (`usg_...`). Soft refs to `request_id`, `client_id`, `provider_id`, `credential_id`, `model_group_public_id`. | Paginated attempts via `GET /admin/v1/usage/events` (`limit`, `cursor`) and model-grouped summary via `GET /admin/v1/usage/summary?group_by=model`. |
| `usage_daily` | `PK (date, provider_id, credential_id)`. Soft refs; retained indefinitely. | Today's aggregate (`usage_today` in `/dashboard`) and all-time grouped aggregates (`group_by=provider|credential|day`) via `GET /admin/v1/usage/summary`. |
| `quota_snapshots` | `id` (`qts_...`). Soft refs to `provider_id`, `credential_id`. | Latest snapshot per `(credential_id, metric)` via `GET /admin/v1/quotas` and embedded per credential in `GET /admin/v1/dashboard`. |
| `hosting_metrics` | `id` (`hmt_...`). Standalone snapshots. | Latest `worker_requests_daily`, `worker_errors_daily`, `worker_cpu_p50_us` envelopes via `GET /admin/v1/hosting` & `/dashboard` (note: `worker_subrequests_daily` is stored by refresh but **not exposed** in `getHostingReport()`). |
| `alert_events` | `id` (`alt_...`). Dedupe by `dedupe_key` (`1h`). | Open alerts (`limit 50`) in `/dashboard`; all or open alerts (`?open=true&limit=`) via `GET /admin/v1/alerts`. |
| `settings` | `key` (PK), `value_json`. | All 29 keys via `GET /admin/v1/settings` and `GET /admin/v1/backup/export`. |
| `audit_events` | `id` (`aud_...`). Standalone control-plane log. | Paginated list via `GET /admin/v1/audit` (`limit`, `cursor`). |
| `rate_limit_windows` | `PK (scope, window_start)`. Ephemeral fixed windows. | **Not directly exposed** to Flutter (rate limit headers `x-ratelimit-*` returned on admin responses; active gateway windows not queryable). |
| `rotation_state` | `scope` (PK). Round-robin counter. | **Not exposed** to Flutter (internal routing state only). |

### 5.3 KV Cache Strategy (`VERIFIED`)
- `backend/src/services/cache.ts:3-43`: Uses KV **only** for `models:public:v1` (TTL `300s`), read by `GET /v1/models` and invalidated on provider, model, fallback group, routing policy, and live backup import writes. `meta:build:v1` (documented in `docs/01-architecture.md:266`) is **NOT IMPLEMENTED**. KV failures gracefully fall back to D1.
