# RelayNest — Full Project Technical Audit

- **Audit Date:** 2026-12-11
- **Audit Mode:** Strictly read-only inspection across actual source code, SQL migrations, GitHub Actions CI logs, and project documentation.
- **Immutability Confirmed:** Zero edits made to `backend/`, `mobile/`, `docs/00-master-spec.md`, `.github/`, or any existing root markdown files; zero deploys, commits, or Cloudflare state mutations performed.

---

## 1. Project Overview

- **Product Purpose:** RelayNest (*"One Gateway. Multiple AI Providers. Full Control."*) is a single-owner AI API aggregation gateway on Cloudflare Workers + D1 + KV paired with a Material 3 Android administration app (`relaynest_mobile`).
- **Main Objectives:**
  1. Serve one OpenAI-compatible gateway base URL (`POST /v1/chat/completions`, `GET /v1/models`) authenticated via RelayNest-issued `rn_...` client keys rather than exposing upstream provider keys (`docs/00-master-spec.md`, `backend/src/routes/gateway.routes.ts`, `backend/src/routes/models.routes.ts`).
  2. Aggregate and fail over across heterogeneous upstream providers (`openai_compatible` specializing OpenRouter/Groq/Cerebras, `gemini`, and `generic_http`) inside explicit capability-checked `fallback_groups` (`backend/src/services/routing.service.ts`).
  3. Enforce `free_only` policy by default (`0002_seed_defaults.sql:26`), honest source-labeled metrics (`MetricEnvelope`), encrypted credential storage (`AES-256-GCM`), SSRF protection, and Cloudflare Free-plan D1 daily write protection (`0004_d1_write_budget.sql`).
- **Intended Users:** Single owner/operator administering providers, keys, routing, monitoring, and backups via the Android app; external apps/tools calling `/v1/*` with `rn_...` tokens (`docs/00-master-spec.md:59,278-279`).
- **Core Architecture:** Edge serverless gateway (`Hono` on Cloudflare Workers) backed by D1 SQLite (`18` tables across `0001..0004`) and KV (`models:public:v1`), managed over `/admin/v1/*` by a Flutter Android app (`Provider` state, `flutter_secure_storage` Keystore, `http` client, Kotlin `FLAG_SECURE` bridge).
- **What RelayNest IS and IS NOT:**
  - **IS:** An owner-only AI API gateway + mobile control panel.
  - **IS NOT:** A chat client, prompt composer, AI playground, multi-tenant SaaS, user signup/password-login/JWT backend, or billing/paid-tier auto-switcher (`mobile/lib/app/routes.dart:1-18`, `backend/src/services/auth.service.ts:62-95`, `docs/00-master-spec.md:35,59,272-279`).

---

## 2. Repository Information

Inspection of both GitHub remotes and local disk uncovered a **critical two-repository split plus uncommitted local files**:

| Artifact Source | Remote URL / Path | Branch | Verified Commit SHA | Observed Contents & Status |
|---|---|---|---|---|
| **Backend Repository (`HAVENORA1/RelayNest`)** | `https://github.com/HAVENORA1/RelayNest.git` | `main` | `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca` | Merge of `fix/d1-write-budget-guard` (`cf410ff3d126eef1bf68d2a03b9170e62485d6d4`) atop `67a99b8b81f90b216b7928f7f19e963e81f54e03` (`tree` byte-for-byte identical to `cf410ff3`). Contains `.github/` (`backend-ci.yml`, `staging-verify.yml`), `backend/`, `docs/` (`00..10`), and root Phase 1/2 docs. **Contains NO `mobile/` directory.** |
| **Mobile Repository (`HAVENORA1/Tikala`)** | `https://github.com/HAVENORA1/Tikala.git` *(private)* | `main` | `8e9979af99308d2d123fa9ed6cb1a96627a9fc31` *(code: `3c0123808dd15e8a34b7328fc5ee1b2db7e05930`)* | Contains `.github/workflows/mobile-ci.yml`, `mobile/` (Flutter Stage 0–4 + Follow-Up), `docs/` (`00..10`), `PHASE_3_*`, `STAGE_0..4_*`, `VERIFICATION_STATUS.md`, Phase 3 `PROGRESS.md`. **Contains NO `backend/` directory.** Dual-repo layout preserved per owner decision. |
| **Public Review Docs (`HAVENORA1/relaynest-review-docs`)** | `https://github.com/HAVENORA1/relaynest-review-docs.git` *(public)* | `main` | `86a4f0dd41147dee5d9992a177e520d34d0db26f` | Docs-only mirror of `docs/audit/` (zero secrets or runtime code; readable via `raw.githubusercontent.com`). |
| **Local Workspace** | `/data/user/0/ai.antigem/files/home/projects/relaynest` *(often written `/projects/relaynest`; `remote private -> HAVENORA1/Tikala.git`)* | `master` | `26c1a137` *(base Phase 1 commit + working overlay)* | Uncommitted superset on disk: `backend/` matches `HAVENORA1/RelayNest` `857a37aa` **plus unpushed** `backend/scripts/verify-staging-d1-budget.ts`; `mobile/` matches `HAVENORA1/Tikala` `8e9979af` (`0` file diff); `docs/` (`00..10` + Phase 0 `03-api-contract.md` §7.4 + `docs/audit/`), `docs/00-master-spec.md` unchanged at `cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef`, Phase A design docs (`0005_accounts.sql` design only), Phase 0 aligned root docs, and `PHASE_0_COMPLETION_REPORT.md`. *(Note: literal `/projects/relaynest` does not exist on disk.)* |

- **Uncommitted / Local-Only Code Outside Git:**
  - `backend/scripts/verify-staging-d1-budget.ts` (exists only locally in `/projects/relaynest/backend/scripts/`, removed from git before `857a37aa`).
  - All Phase A Account Architecture docs (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` Rev 6 and `PHASE_A_*`), `D1_WRITE_BUDGET_GUARD_VERIFICATION_REPORT.md`, and archive bundles (`*.zip`).

---

## 3. Complete Architecture

1. **Cloudflare Workers & Hono (`backend/src/index.ts`, `backend/src/container.ts`, `backend/wrangler.toml`):**
   - `compatibility_date = "2026-03-01"`, hourly Cron Trigger `crons = ["0 * * * *"]`.
   - `createApp(options)` mounts `requestIdMiddleware`, `corsMiddleware`, `app.onError(handleAppError)`, health routes, gateway routes (`/v1/models`, `/v1/chat/completions`), and `/admin/v1/*` protected by pre-auth IP rate limiting -> `rna_` auth -> post-auth D1 global rate limiting.
   - `createContainer(env, preAuthLimiter)` wires 12 repositories and 21 domain services per Worker request.
2. **TypeScript Toolchain (`backend/package.json`):** `hono ^4.7.0`, `zod ^3.24.0`, `typescript ^5.9.3`, `vitest ^3.2.4`, `@cloudflare/vitest-pool-workers ^0.12.21`, `wrangler ^4.172.1`, managed via `pnpm@12.22.0`.
3. **D1 & KV Data Layer (`backend/migrations/`, `backend/src/services/cache.ts`):**
   - D1 (`env.DB`) stores all config, hashed `rn_` keys, encrypted secrets, routing policy, rate limits, usage/gateway telemetry, quotas, hosting snapshots, alerts, audits, rotation cursor, and D1 write-budget leases.
   - KV (`env.KV`) caches `models:public:v1` (`TTL` read-through) and is invalidated on provider, group, model, routing, and backup mutations; falls back gracefully on KV failure (`cache.ts`, `rate-limit-and-budget.test.ts`).
4. **Provider Adapters (`backend/src/adapters/`):**
   - `ProviderAdapter` contract implemented across `OpenAICompatibleAdapter`, `OpenRouterAdapter`, `GroqAdapter`, `CerebrasAdapter`, `GeminiAdapter`, and `GenericHttpAdapter`, selected dynamically by `resolveAdapter(adapterType, baseUrl, providerName)`.
5. **Routing, Fallback & API Gateway (`backend/src/routes/gateway.routes.ts`, `routing.service.ts`, `execution.service.ts`, `fallback.service.ts`):**
   - Strict `zod` gateway schema (`GatewayChatRequestSchema`), pre-attempt capability floor check (`400`) preceding `free_only` policy rejection (`503`), cooldown/circuit filtering (`503` + `Retry-After`), multi-attempt fallback (`max_total_attempts` 1..5, `max_per_provider_attempts` 1..2), and SSE streaming.
6. **Flutter Android Client (`mobile/lib/`):**
   - `RelayNestApp` wraps `AuthController` (`ChangeNotifierProvider`), branching `_AuthGate` between `ConnectScreen` and `_AuthenticatedRelayNestShell` (`Dashboard`, `Providers`, `API Keys`), using `RelayNestApiClient` (`http.Client`), `FlutterSecureStorageCredentialStore` (`AndroidOptions(storageNamespace: 'relaynest_credentials', migrateWithBackup: false)`), `MethodChannelScreenSecurityController` (`com.relaynest.app/window_security`), and `FlutterClipboardService`.

---

## 4. Backend Audit (`HAVENORA1/RelayNest` @ `857a37aa`)

| Module | Primary Source Files & Symbols | Implemented Behavior & Verified Gaps |
|---|---|---|
| **Authentication** | `src/middleware/auth.middleware.ts` (`createGatewayAuthMiddleware`, `createAdminAuthMiddleware`), `src/services/auth.service.ts` (`AuthService.authenticateAdmin`, `AuthService.authenticateGateway`, `extractBearerToken`) | Admin requires `rna_` (min len 16), SHA-256 hashed and compared via `constantTimeEqual()` against `env.OWNER_ADMIN_TOKEN_HASH` (**0 D1 queries**). Gateway requires `rn_` (min len 16), hashed vs `gateway_clients.key_hash` (`enabled = 1 AND revoked_at IS NULL`). No user registration, password login, or JWT refresh (by v1 design). |
| **Provider Management** | `src/routes/admin/providers.routes.ts`, `src/services/provider.service.ts` (`ProviderService`, `toProviderDto`), `src/repositories/providers.repository.ts` (`ProvidersRepository`) | List, get, create, patch, delete (`deleteWithChildren` atomic `db.batch`), `POST /providers/:id/test`, `GET /providers/:id/remote-models`. Validated via `validateProviderUrl()`, `validateExtraHeaders()`, and platform timeout cap. **Gaps:** `GenericHttpAdapter.testConnection` always returns `ok: false`, causing `ProviderService.testConnection` to mark provider `degraded` & raise alert; `ProviderUpdateSchema` (`admin.schema.ts:64-78`) lacks `reset_health`; `toProviderDto` (`provider.service.ts:37-65`) omits `last_failure_at` (`0003_circuit_window.sql`). |
| **Account Management** | *None in `HAVENORA1/RelayNest`* | **NOT IMPLEMENTED.** Schema (`accounts`, `model_account_eligibility`), legacy backfill, account circuit breakers, and `/admin/v1/accounts*` exist only locally in `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (Rev 6). Only inactive index cost constants (`TABLE_INDEX_SPECS.accounts`, `accountsSchemaActive`) exist in `src/utils/d1-write-accounting.ts:31-98,286-320`. |
| **Credential Management** | `src/routes/admin/credentials.routes.ts`, `src/services/credential.service.ts` (`CredentialService`, `toMaskedCredentialDto`), `src/services/encryption.service.ts` (`EncryptionService`), `src/repositories/credentials.repository.ts` | Multiple credentials per `provider_id`; AES-256-GCM encrypted with `aad = relaynest:credential:<providerId>:<credentialId>`; never returns ciphertext (`key_fingerprint` only); supports `reset_health` via `PATCH`; `POST /credentials/:id/test` + `GET /admin/v1/quotas` (`QuotaService`). **Gaps:** Any failed `/test` (including timeout/503/`generic_http`) sets `health_status = 'invalid'` (`credential.service.ts:242-249`); no bulk `v1 -> v2` re-encryption endpoint exists despite `CREDENTIAL_ENCRYPTION_KEY_V2` support. |
| **Model & Group Management** | `src/routes/admin/groups.routes.ts`, `src/routes/admin/models.routes.ts`, `src/services/fallback-group.service.ts`, `src/services/model.service.ts`, `src/repositories/{fallback-groups,models}.repository.ts` | Explicit `fallback_groups` (`ux_fallback_groups_public`), capability floor checking (`checkModelSatisfiesGroupFloor`), `models` CRUD (`ux_models_group_provider_upstream`), `POST /models/:id/test`, KV `models:public:v1` invalidation on every write. |
| **API Key (`rn_`) Management** | `src/routes/admin/keys.routes.ts`, `src/services/gateway-key.service.ts`, `src/repositories/keys.repository.ts` | List masked keys (`key_prefix`, `key_last4`, `last_used_at`), create (plaintext `rn_` returned once), revoke (`POST /keys/:id/revoke`), delete (`DELETE /keys/:id`), atomic rotate (`POST /keys/:id/rotate` -> `keysRepo.rotateAtomic()`). **Gap:** No `PATCH /admin/v1/keys/:id` to rename label, toggle enabled, or update `rate_limit_per_min` in place. |
| **Gateway Endpoints** | `src/routes/gateway.routes.ts` (`/v1/chat/completions`), `src/routes/models.routes.ts` (`/v1/models`), `src/schemas/gateway.schema.ts` | Rejects conflicting `max_tokens` & `max_completion_tokens`, normalizes `stream_options.include_usage`, enforces bounded request body (`gateway.body_limit_bytes`) and message length (`gateway.message_text_limit_chars`), sets `X-Request-Id` & `X-RateLimit-*`. |
| **Provider Adapters** | `src/adapters/{index,adapter.interface,normalize,streaming,openai-compatible,openrouter,groq,cerebras,gemini,generic-http}.ts` | Implements chat payload translation, role alternation & `systemInstruction` for Gemini, custom path/headers for Generic HTTP, OpenAI SSE framing & Gemini `:streamGenerateContent?alt=sse` translation, error classification, and quota header parsing (`OpenRouterAdapter` `/key`, `GroqAdapter` `x-ratelimit-*`). Live third-party endpoints untested. |
| **Routing & Fallback** | `src/services/routing.service.ts` (`RoutingService`), `src/services/fallback.service.ts` (`FallbackService`), `src/repositories/routing.repository.ts` | `GET/PATCH /admin/v1/routing` (`priority`, `round_robin` via `rotation_state`, `least_recently_used`, `least_observed_usage`). Enforces two-layer capability matching before `free_only`, `auto` deduplication by `(provider_id, upstream_model_id, credential_id)`, credential cooldown exponential backoff (`429`/`Retry-After`), invalidation on auth failures (`401/403`), and atomic `providersRepo.recordFailureAtomic()` circuit breaker (`circuit_window_seconds`, `circuit_failure_threshold`, `circuit_cooldown_seconds`). **Gap:** Circuit breaker is provider-level, not account-level (`PHASE A` still unimplemented). |
| **Execution & Streaming** | `src/services/execution.service.ts` (`ExecutionService.executeChatCompletion`), `src/adapters/streaming.ts` | Bounded overall & per-attempt budgets (`minAttemptBudgetMs` 2000ms), immediate fail-fast on non-retryable `4xx`, SSE pre-stream fallback & zero post-first-byte retry, idle timeout (`gateway.stream_idle_timeout_ms`), max stream timeout (`gateway.stream_max_duration_ms`), downstream `stream.cancel()` upstream reader abort, `stream_options.include_usage`, estimated token fallback (`utils/tokens.ts`), and `WriteBudgetService` SSE heartbeat lease cancellation. |
| **Usage Tracking, Requests, Alerts, Settings, Audit, Hosting, Backup** | `src/services/{usage,quota,alerts,settings,audit,hosting-metrics,backup,cron}.service.ts`, `src/repositories/usage.repository.ts`, `src/routes/admin/{usage,dashboard,hosting,alerts,settings,backup,audit,diagnostics}.routes.ts` | **Gaps verified directly in code:** (1) `UsageRepository.summarizeUsage` (`usage.repository.ts:305-372`) ignores `sinceMs` when `groupBy` is `day`, `provider`, or `credential`; (2) `UsageRepository.listUsageEvents` (`line 285`) & `AuditRepository.list` (`line 33`) use strict `created_at < ?` (can miss same-ms ties) and lack filter query params; (3) `gateway_requests` only returns latest 10 rows inside `/admin/v1/dashboard` (`getRecentRequests(10)`, missing `provider` & `tokens_total`), with no paginated `/admin/v1/requests`; (4) `HostingMetricsService.getHostingReport()` omits `worker_subrequests_daily` saved by `refreshFromCloudflareAnalytics()` (`line 106`); (5) `BackupService` supports non-secret export/import (`allowAllowlistChange` safety flag), **no** encrypted `rnbackup1` export/import. |
| **Rate Limiting** | `src/services/rate-limit.service.ts`, `src/middleware/rate-limit.middleware.ts`, `src/repositories/rate-limit.repository.ts` | Gateway `gw:` & `gw_daily:` + post-auth `admin:global` use atomic `INSERT ... ON CONFLICT DO UPDATE ... RETURNING count` in D1 (`rate_limit_windows`), preserving `gw_daily:` rows across 600s cleanup; fails closed (`503`) if D1 fails. Pre-auth `/admin/v1/*` uses `env.RATE_LIMITER` (fail-open warn if bound & errors) + bounded `InMemoryIpLimiter(2000)` (`0` D1 writes); ignores `x-forwarded-for`/`x-real-ip` in prod when `cf-connecting-ip` absent. |
| **D1 Write Budget Guard (`0004`)** | `src/utils/tracked-d1.ts`, `src/utils/d1-write-accounting.ts`, `src/repositories/write-budget.repository.ts`, `src/services/write-budget.service.ts`, `src/services/cron.service.ts`, `src/routes/gateway.routes.ts` | When `security.d1_write_guard_enabled = true` (`false` by default in `0002_seed_defaults.sql:64`): atomic conditional `reserveAtomic()`, SSE lease upgrades + periodic heartbeats (aborts stream with `write-budget lease lost` if lost/failed), idempotent `reconcile()` pinned to `handle.utcDate`, expired-lease `recoverExpiredReservations()`, `75/85/95/98/99.5%` staged degradation/hard-stop, `TrackedD1PreparedStatement.first()` direct read delegation (`isReadOnlySql()`), and conservative `TrackedD1Database.batch()` failure accounting skipping confirmed SQLite/D1 rollbacks (`isConfirmedBatchRollback()`). |
| **KV Integration** | `src/services/cache.ts` (`readPublicModelsCache`, `writePublicModelsCache`, `invalidatePublicModelsCache`) | Caches `/v1/models` (`models:public:v1`), invalidated by provider/group/model/routing/backup mutations; fail-open with `safeLog` warning on KV failure. |
| **Error Handling** | `src/middleware/error.middleware.ts`, `src/utils/errors.ts` | Standardized `{ error: { code, message, type, param?, retryable, request_id, details?, reason?, missing_features?, retry_after_seconds? } }` envelope, `X-Request-Id`, `Retry-After`, safe 500 fallback masking internal exceptions. |

---

## 5. Database Audit (`HAVENORA1/RelayNest/backend/migrations/`)

- **Canonical Migration Sequence (`backend/migrations/`):**
  1. `0001_init.sql` (`16` tables, `16` secondary/unique indexes): `providers`, `credentials` (`FK provider_id ON DELETE CASCADE`), `fallback_groups` (`ux_fallback_groups_public`), `models` (`FK provider_id & group_id ON DELETE CASCADE`, `ux_models_group_provider_upstream`), `routing_policies`, `gateway_clients` (`ux_gateway_clients_hash`), `gateway_requests`, `rate_limit_windows` (`PK (scope, window_start)`), `usage_events`, `usage_daily` (`PK (date, provider_id, credential_id)`), `quota_snapshots`, `hosting_metrics`, `alert_events`, `settings`, `audit_events`, `rotation_state`.
  2. `0002_seed_defaults.sql`: Idempotently inserts `routing_policies` row `'default'` (`free_only = 1`, `selection_strategy = 'priority'`, `max_total_attempts = 3`, `max_per_provider_attempts = 1`) and `29` default rows in `settings` (`security.d1_write_guard_enabled = 'false'` at `line 64`).
  3. `0003_circuit_window.sql`: Adds `providers.last_failure_at INTEGER`.
  4. `0004_d1_write_budget.sql`: Creates `d1_write_budget_daily` (`CHECK (reserved_writes >= 0)`, `observed_writes >= 0`, `estimated_writes >= 0`, `highest_stage_alert IN (0,75,85,95)`) and `d1_write_reservations` (`CHECK (status IN ('active','reconciled','recovered'))`, `is_streaming IN (0,1)`), plus `idx_d1_write_reservations_recover(status, expires_at)`.
  5. **`0005_accounts.sql (PLANNED — NOT CREATED)`**: Planned Account Architecture migration (`DESIGN ONLY` in `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`). *(Historical note: superseded pre-Phase-0 draft name `0004_accounts.sql` was retired cleanly in Phase 0.)*
- **Repositories (`12` files in `backend/src/repositories/`):** `providers`, `credentials`, `fallback-groups`, `models`, `keys`, `rate-limit`, `routing`, `usage`, `settings`, `alerts`, `audit`, `write-budget`.
- **Execution & Test Coverage Status:**
  - `node:sqlite` (`tests/migrations.test.ts` + all 9 Vitest files): `0001`–`0004` verified passing (`48/48` tests, `857a37aa`).
  - `workerd` Miniflare (`tests/workers/workerd-smoke.test.ts`, CI Run `48750851533`): `0001`–`0004`, `UPDATE RETURNING`, `CHECK`/`FK`, and `db.batch()` rollback verified passing (`4/4` tests).
  - Staging D1 (`relaynest-db-staging` `fa9d6e73-3dd8-401d-84df-969e2a84912e`): `0001`–`0004` applied & verified in CI Run `48744659575` (`3e516f7a`). Current staging sync state after `857a37aa` runtime code edits: `NOT VERIFIED — evidence unavailable.` (only `tracked-d1.ts` changed cleanly; SQL didn't change).
  - Production D1 (`relaynest-db`): Unprovisioned placeholder (`00000000-0000-0000-0000-000000000000`).
- **D1 Accounting Reconciliation Note for `0005_accounts.sql (PLANNED — NOT CREATED)`:** Committed `d1-write-accounting.ts` (`accountsSchemaActive = false`) reconciliation items are documented in `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (`§§2.4, 5.5`). Rev 6's `res_b0`/`res_b1` `d1_write_budget_daily` draft is superseded by `0004_d1_write_budget.sql` (`reserved_writes` + `d1_write_reservations`), and `0005_accounts.sql` must preserve `0004` tables unchanged.

---

## 6. Security Audit

| Domain | Mechanism & Source Evidence | Verified Strengths | Residual Risks / Gaps |
|---|---|---|---|
| **Authentication & Authorization** | `auth.service.ts`, `auth.middleware.ts` | Separate prefixes (`rna_` admin vs `rn_` gateway, min 16 chars), SHA-256 + `constantTimeEqual`, `0` D1 reads for admin auth, `401` auto-clear in Flutter (`auth_controller.dart`). | Single static owner admin token (`OWNER_ADMIN_TOKEN_HASH`); revoking a lost phone requires CLI `wrangler secret put` rotation (by v1 design). |
| **AES-256-GCM Credential Encryption** | `encryption.service.ts`, `crypto.ts` | Random 12-byte IV + Web Crypto AES-GCM bound with AAD `relaynest:credential:<providerId>:<credentialId>`; supports dual key versions `v1`/`v2` on decrypt. | Missing `/admin/v1/credentials/reencrypt` endpoint to migrate `v1` rows to `v2` after rotating `CREDENTIAL_ENCRYPTION_ACTIVE_VERSION`. |
| **API Key (`rn_`) Protection** | `gateway-key.service.ts`, `mobile/lib/features/keys/keys_controller.dart`, `one_time_key_reveal_dialog.dart`, `MainActivity.kt` | Backend stores SHA-256 hash only; returns plaintext once. Mobile enables Kotlin `FLAG_SECURE` during create/rotate reveal & credential entry, clears secret on Done/Back/401/logout/dispose, uses async-safe SHA-256 digest matching for 60s clipboard cleanup. | Hardware `FLAG_SECURE` blocking, Keystore persistence, and OEM clipboard managers tested in widget mocks only (`NOT VERIFIED — evidence unavailable.` on physical device). |
| **Input Validation & SSRF** | `admin.schema.ts`, `gateway.schema.ts`, `ssrf.ts`, `validation.middleware.ts`, `mobile/lib/core/utils/provider_validators.dart` | Zod `.strict()` schemas, bounded JSON body sizes (`readBoundedJsonBody`), `ssrf.ts` rejects non-HTTPS/port!=443 in prod, IPv4/IPv6/hex/octal IPs, metadata/local domains, embedded userinfo, CRLF & hop-by-hop/auth headers, `redirect: 'manual'`, plus host allowlist (`security.provider_host_allowlist`). | Cloudflare Worker `fetch()` cannot inspect post-DNS resolved socket IPs (`ssrf.ts:79-83`), so non-allowlisted public domains remain vulnerable to DNS rebinding unless allowlist is populated. Also `auth_type = 'custom_header'` sets `ctx.provider.authHeaderName` after `validateExtraHeaders` blocklist is bypassed? **Wait check:** `custom_header` allows configuring auth header name (checked cleanly on `ProviderCreateSchema`). |
| **Mobile Storage & Network Config** | `mobile/android/app/src/main/AndroidManifest.xml`, `src/main/res/xml/network_security_config.xml`, `src/debug/res/xml/network_security_config.xml`, `secure_storage_service.dart`, `app_build_config.dart`, `android/app/build.gradle.kts` | `android:allowBackup="false"`, release `cleartextTrafficPermitted="false"`, debug cleartext scoped solely to `localhost`, `127.0.0.1`, `::1`, `10.0.2.2`, Keystore-only credential storage (`migrateWithBackup: false`, no `shared_preferences`). | Release APK signing config absent (`build.gradle.kts:27-31`); no root/Magisk/tamper detection (not required by spec, noted for owner awareness). |
| **Rate Limiting & Budget Protection** | `rate-limit.service.ts`, `wrangler.toml`, `0002_seed_defaults.sql` | `InMemoryIpLimiter` zero-D1 pre-auth check + fail-closed D1 limiters + `0004` daily write budget guard. | Prod `wrangler.toml:24-27` has `[[ratelimits]]` commented out; `security.d1_write_guard_enabled` seeds `false` (`0002_seed_defaults.sql:64`). |
| **Logging & Backup Safety** | `redact.ts`, `error.middleware.ts`, `backup.service.ts` | `safeLog` redacts `rn_`, `rna_`, `sk-`, `gsk_`, `AIza`, `Bearer`, sensitive keys; `corsMiddleware` denies `OPTIONS` (`403`); backup export excludes secrets; `backup/import` blocks silent `security.provider_host_allowlist` edits without `allowAllowlistChange`. | Encrypted full backup (`rnbackup1`) is not implemented, forcing manual secret re-entry after disaster recovery. |

---

## 7. Flutter Android Audit (`HAVENORA1/Tikala/mobile/` @ `8e9979af` / `3c012380`)

- **Project Structure & Dependencies (`mobile/pubspec.yaml`):** `flutter >=3.50.0`, `sdk ^3.13.0`, `flutter_secure_storage ^11.2.0`, `http ^1.6.0`, `intl ^0.20.3`, `material_ui ^1.13.0`, `provider ^6.1.5+1`, `flutter_lints ^6.0.0`. Android `minSdk = 26`, `applicationId = "com.relaynest.app"`, Kotlin JVM 17.
- **Navigation & Screens (`lib/app/app.dart`, `lib/app/routes.dart`):**
  - `_AuthGate` switches between splash loader, `ConnectScreen`, and `_AuthenticatedRelayNestShell` (`NavigationBar` with 3 tabs: **Dashboard**, **Providers**, **API Keys**; pushing `CredentialsScreen`, `ProviderDetailsScreen`, `ProviderFormScreen`, `CredentialDetailsScreen`, `CredentialFormScreen`). Connected landing shell `ConnectedShellScreen` route retained.
- **State Management:** Explicit `ChangeNotifier` controllers (`AuthController`, `DashboardController`, `ProvidersController`, `KeysController`) with `Provider` (`MultiProvider`) — clean in-flight dedupe locks (`_inFlightRefresh`, `_isSubmitting`), cooperative test cancellation tokens, stale-data retention on failed dashboard refresh, and logout/401 full wipe (`handleLogoutOrSessionCleared`).
- **API Client (`lib/core/api/api_client.dart`, `1041` lines):** Centralizes `GET/POST/PATCH/DELETE` with `Authorization: Bearer rna_...`, timeouts, `X-Request-Id`, `X-RateLimit-*`, `Retry-After` extraction, strict JSON `{ "data": ... }` / `{ "error": ... }` envelope parsing, covering `/health`, `/admin/v1/session`, `/admin/v1/dashboard`, `/admin/v1/keys*`, `/admin/v1/providers*`, `/admin/v1/credentials*`, and `/admin/v1/quotas`.
- **Stage Implementation Inventory:**
  - **Authentication (Stage 1):** Connect/Setup (`ConnectScreen`) + Keystore persistence (`FlutterSecureStorageCredentialStore`) + `AppBuildConfig` URL normalization/validation + `rna_` validation (**COMPLETE** in CI).
  - **Monitoring Overview (Stage 2):** `DashboardScreen` + 6 widgets (`SystemStatusCard`, `OverviewMetricsGrid`, `ProviderOverviewSection`, `CredentialsKeysOverviewSection`, `UsageOverviewSection`, `RecentRequestsSection`) showing connection status, health, gateway base URL, summary counts, usage today, and latest 10 requests (**COMPLETE** in CI).
  - **API Key Management (Stage 3):** `ApiKeysScreen`, `CreateKeyDialog`, `GatewayKeyCard`, `OneTimeKeyRevealDialog` + `KeysController` (`createKey`, `rotateKey`, `revokeKey`, `deleteKey`, race-safe `copyRevealSecret`, `clearCopiedSecretClipboardNow`, `FLAG_SECURE`) (**COMPLETE** in CI).
  - **Provider & Credential Management (Stage 4):** `ProvidersScreen`, `ProviderDetailsScreen`, `ProviderFormScreen`, `CredentialsScreen`, `CredentialDetailsScreen`, `CredentialFormScreen`, `ConnectionTestResultDialog` + `ProvidersController` (`generic_http` test guard, confirmation before credential `/test`, unknown adapter/auth enum preservation, per-credential quotas) (**COMPLETE** in CI).
  - **Account Management / Model Management / Fallback Management / Detailed Usage, Hosting, Alerts, Audit / Settings / Backup & Restore (Stages 5–7):** **NOT IMPLEMENTED.**

---

## 8. Backend–Mobile Integration Analysis

- **Working Contracts (Stages 0–4 Verified Against Mocks Matching `857a37aa`):**
  - `GET /health`, `GET /admin/v1/session`, `GET /admin/v1/dashboard`, `/admin/v1/keys*`, `/admin/v1/providers*`, `/admin/v1/providers/:providerId/credentials`, `/admin/v1/credentials*`, and `/admin/v1/quotas` align cleanly in DTO models (`dashboard_data.dart`, `gateway_key.dart`, `provider_credential.dart`, `session_info.dart`, `STAGE_4_API_COMPATIBILITY_REPORT.md`).
- **Authentication Compatibility:** Compatible (`Bearer rna_...` on both sides). CORS rejects browser `OPTIONS` with `403`, so Flutter Web dev cannot connect without native Android (`dart:io`), which is intentional.
- **Unconsumed Backend Endpoints (Missing Flutter Stages 5–7):** `/admin/v1/groups*`, `/admin/v1/models*`, `/admin/v1/routing`, `/admin/v1/usage/summary`, `/admin/v1/usage/events`, `/admin/v1/hosting*`, `/admin/v1/alerts*`, `/admin/v1/settings`, `/admin/v1/backup/*`, `/admin/v1/audit`, `/admin/v1/diagnostics`.
- **Missing Backend Features Affecting Future Mobile Stages 3–7 & Phase A:**
  - `GET /admin/v1/requests` (full paginated `gateway_requests`; dashboard caps at 10).
  - `PATCH /admin/v1/keys/:id` (edit label / rate limit / enabled without rotating secret).
  - `POST /admin/v1/providers/:id/reset-health` (clear open provider circuit without running `/test`).
  - `?since=` fix on `GET /admin/v1/usage/summary` for `provider`/`credential`/`day`.
  - `/admin/v1/accounts*` and `model_account_eligibility` (Phase A design not yet in backend).
- **Spec-vs-Implementation Envelope Divergences (Already Solved by Stages 1–4 Mobile DTOs, Must Remain Known for Stages 5–7):**
  - `docs/03-api-contract.md` vs actual backend: `/admin/v1/usage/events` & `/admin/v1/audit` return `{ data: { items, next_cursor } }`; `/admin/v1/alerts` returns `{ data: [...] }`; `/admin/v1/session` omits `gateway_base_url` (served on `/admin/v1/dashboard`); `/admin/v1/dashboard` returns full resource arrays rather than `{ total, enabled }` count summaries.

---

## 9. Testing and CI Evidence

### A. Backend (`HAVENORA1/RelayNest`)
- **Latest `main` CI Workflow (`.github/workflows/backend-ci.yml`, Run `48750851533` on `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca`, Ubuntu, Node `22`, `pnpm@12.22.0`):** **`success`**
  - `pnpm typecheck` (`tsc -p tsconfig.json --noEmit && tsc -p tsconfig.test.json --noEmit`): **PASS (`0` errors)**
  - `pnpm test` (`vitest run`, `node:sqlite`): **PASS — `9` files, `48/48` tests** (also independently re-run locally during this audit: `9 passed (9)`, `48 passed (48)` in `10.41s`):
    - `tests/adapters.test.ts` (`6` tests) — adapter mappings, normalization, Gemini params, OpenRouter cost/quotas
    - `tests/admin-crud.test.ts` (`1` comprehensive test) — CRUD, masking, dashboard, alerts, audit, settings, backup
    - `tests/crypto-security.test.ts` (`5` tests) — AES-GCM v1/v2 AAD, constant-time auth, SSRF URL/header guards, redaction
    - `tests/d1-write-budget-guard.test.ts` (`12` tests) — reservation, SSE heartbeats, crash lease recovery, stages 75–99.5%, cron chunking, `.first()` read delegation, `batch()` ambiguous vs rolled-back failure accounting
    - `tests/migrations.test.ts` (`2` tests) — `0001..0004` schema + defaults
    - `tests/phase22-hardening.test.ts` (`7` tests) — SSE timeouts/cancel/post-first-byte errors, allowlist security boundary, `RATE_LIMITER` fail-open
    - `tests/phase23-regression.test.ts` (`4` tests) — stream upstream cancel propagation, prod IP spoofing ignore, `gw_daily:` retention safety
    - `tests/rate-limit-and-budget.test.ts` (`5` tests) — concurrency `60/min` slot integrity, D1 failure 503 vs post-response 200, KV fallback, CF GraphQL mock, write-budget counts
    - `tests/routing-fallback.test.ts` (`6` tests) — capabilities before `free_only`, `round_robin`/`LRU`/`least_used`, cooldown backoff, atomic circuit, timeouts
  - `pnpm test:workers` (`vitest run -c vitest.workers.config.ts` inside `workerd`): **PASS — `1` file (`tests/workers/workerd-smoke.test.ts`), `4/4` tests** (`0001..0004` migrations + `RETURNING` + FK + batch rollback + KV + `RATE_LIMITER`, `/health` + `/session`, Web Crypto AES-GCM, `0004` SQL reservation/recovery inside `workerd`)
  - `pnpm exec wrangler deploy --dry-run --outdir dist`: **PASS (`Total Upload: 576.90 KiB / gzip: 109.08 KiB`)**
- **Previous Staging Workflow Run (`48744659575` on pre-cleanup `fix/d1-write-budget-guard` `3e516f7a`):** **PASS** on `relaynest-staging` + `relaynest-db-staging` (worker `42 == 42` observed/estimated D1 writes, `503` hard stop `0` writes, concurrent bursts, mocked-upstream SSE). *Not re-run after `d370a9b6` & `cf410ff3` (`staging-verify.yml` restored to Phase 2 baseline).*

### B. Flutter Mobile (`HAVENORA1/Tikala`)
- **Latest Mobile CI Workflow (`.github/workflows/mobile-ci.yml`, Run `48562247495` on `3c012380`, identical `mobile/` tree to `HEAD` `8e9979af`):** **`success`**
  - Flutter `3.50.2` • Dart `3.14.2`
  - `flutter analyze --fatal-infos`: **PASS (`No issues found! (ran in 9.3s)`)**
  - `flutter test`: **PASS — `18` test files, `111/111` tests**:
    - `test/app_smoke_test.dart` (`1`), `test/core/api_client_dashboard_test.dart` (`3`), `test/core/api_client_keys_test.dart` (`3`), `test/core/api_client_providers_test.dart` (`4`), `test/core/api_client_test.dart` (`9`), `test/core/auth_controller_test.dart` (`3`), `test/core/dashboard_controller_test.dart` (`3`), `test/core/dashboard_data_test.dart` (`4`), `test/core/gateway_key_test.dart` (`11`), `test/core/input_validators_test.dart` (`10`), `test/core/keys_controller_test.dart` (`9`), `test/core/provider_credential_test.dart` (`14`), `test/core/providers_controller_test.dart` (`7`), `test/core/secure_storage_service_test.dart` (`2`), `test/features/api_keys_screen_test.dart` (`7`), `test/features/connect_screen_test.dart` (`2`), `test/features/dashboard_screen_test.dart` (`6`), `test/features/providers_screens_test.dart` (`13`).
  - `flutter build apk --debug`: **PASS (`✓ Built build/app/outputs/flutter-apk/app-debug.apk`, artifact `16414630247`)**
  - Note (`VERIFICATION_STATUS.md:34`): Local download of artifact `16414630247` timed out over Azure CDN (`rc=28`); debug APK binary itself was not extracted/installed locally (`NOT VERIFIED — evidence unavailable.` on physical Android device).

### C. Missing Tests / Unverified Areas
- Live integration tests against real `OpenRouter`, `Groq`, `Gemini`, and `Cerebras` APIs (`NOT VERIFIED — evidence unavailable.`).
- Live Cloudflare GraphQL Analytics API execution with real `CF_ANALYTICS_TOKEN` (`NOT VERIFIED — evidence unavailable.`).
- Live end-to-end Flutter Android APK <-> deployed Cloudflare Worker requests (`NOT VERIFIED — evidence unavailable.`).
- Physical Android device verification of `FLAG_SECURE`, Android Keystore persistence, and OS clipboard timing (`NOT VERIFIED — evidence unavailable.`).
- Signed release APK build & ProGuard/R8 smoke test (`NOT VERIFIED — evidence unavailable.`).
- Regression test proving `GET /admin/v1/usage/summary?since=` filters `provider`/`credential`/`day` (bug currently unfixed).
- Integration/CI tests for Phase A Account Architecture (`0005_accounts.sql` not yet implemented; local `PHASE_A_SQLITE_PROTOTYPE_TEST.sql` prototype exists locally only).

---

## 10. Cloudflare Deployment Status (`backend/wrangler.toml`)

| Environment | Worker Name | D1 Database | KV Namespace | Rate Limit Binding & Vars/Secrets | Deployment Status |
|---|---|---|---|---|---|
| **Staging (`[env.staging]`)** | `relaynest-staging` | `relaynest-db-staging` (`fa9d6e73-3dd8-401d-84df-969e2a84912e`) | `da6b62e6f1d946bd95a5526730ad1541` | `RATE_LIMITER` (`limit=5, period=10`), `crons=[]`, `ENVIRONMENT="staging"` | Previously deployed & tested (`48476748448` Phase 2, `48744659575` D1 Guard at `3e516f7a`). Exact current live code version matching `857a37aa`: **`NOT VERIFIED — evidence unavailable.`** |
| **Production (top-level)** | `relaynest` | `relaynest-db` (`id = "00000000-0000-0000-0000-000000000000"` placeholder) | `id = "00000000-0000-0000-0000-000000000000"` placeholder | `PUBLIC_BASE_URL`, `CF_ACCOUNT_ID`, `[[ratelimits]]` all commented out; secrets (`OWNER_ADMIN_TOKEN_HASH`, `CREDENTIAL_ENCRYPTION_KEY`, `CF_ANALYTICS_TOKEN`) not provisioned in repo. | **NOT DEPLOYED.** Production deployment is explicitly unauthorized without a separate gate. |

---

## 11. Documentation Audit & Conflicts

| Document(s) | Repo / Location | Accuracy Verdict & Conflicts |
|---|---|---|
| `README.md`, `HANDOFF.md`, `PROJECT_CONTEXT.md` | Local aligned in Phase 0; remote copies in `RelayNest` (`857a37aa`) & `Tikala` (`8e9979af`) still stale awaiting commit push | **Aligned Locally (Phase 0) / Stale on Remotes Until Committed.** Local copies updated (`2026-12-11`) to dual-repo baselines `857a37aa`, `8e9979af`/`3c012380`, `86a4f0dd`, `0005_accounts.sql` design-only, Stages 5–7 not started, Production not deployed. (`MIGRATION_GUIDE.md` & `NEXT_AGENT_PROMPT.md` left untouched as historical Dec 9 Antigravity ZIP import guides matching `SHA256SUMS`.) |
| `PROGRESS.md`, `VERIFICATION_STATUS.md` | Local aligned in Phase 0; `RelayNest` (`fb42325b`) vs `Tikala` (`3f232f53`) diverged on remotes | **Diverged Remotely / Aligned Locally (Phase 0).** Remote `RelayNest` `PROGRESS.md` stopped at Dec 10 Stage 2/Staging; `Tikala` stopped at `3c012380`. Local Phase 0 update brings both timelines cleanly to `2026-12-11` (`857a37aa` + `3c012380` + Phase 0). |
| `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` & `PHASE_A_*` | Local `/data/user/0/ai.antigem/files/home/projects/relaynest` | **Aligned in Phase 0 (`0005_accounts.sql`, PLANNED — NOT CREATED).** *(Historical note: superseded pre-Phase-0 draft name `0004_accounts.sql` is retired across all active docs and labeled superseded.)* Reconciled against committed `0004_d1_write_budget.sql` & `d1-write-accounting.ts` (`§§2.4, 5.5`). Zero `0005_accounts.sql` or `accountsSchemaActive` code edits made. |
| `docs/03-api-contract.md` | Local aligned (§7.4 added); remotes still unupdated until committed | **Aligned Locally (`§7.4` Added Non-Breaking Notes).** Documents confirmed `857a37aa` envelopes (`{ data: { items, next_cursor } }` on `/usage/events` & `/audit`, array `/alerts`, `/session` omitting `gateway_base_url`, `/dashboard` full arrays) while keeping `03-api-contract.md` behavior intact for Stages 1–4 and guiding Stages 5–7. (`docs/07-monitoring.md` still reflects original Phase 1 summary counters.) |
| `D1_WRITE_BUDGET_GUARD_VERIFICATION_REPORT.md` | Local `/data/user/0/ai.antigem/files/home/projects/relaynest` only | **Up-to-date through `857a37aa`**, preserved locally and mirrored in `relaynest-review-docs` (`phase-0/`). |

---

## 12. Problems & Blockers

1. **P1 — Uncommitted Phase 0 Docs & Unpushed Local Artifacts:** Phase 0 aligned docs locally (and in `HAVENORA1/relaynest-review-docs`), while `HAVENORA1/RelayNest` and `HAVENORA1/Tikala` remotes still carry pre-Phase-0 markdown docs until the owner approves selectively committing & pushing them (keeping temporary `verify-staging-d1-budget.ts` & `.zip` archives excluded). Target Account migration is cleanly `0005_accounts.sql (PLANNED — NOT CREATED)` (old `0004_accounts.sql` draft name superseded).
2. **P1 — D1 Write-Accounting Reconciliation Pending Phase 2A:** Phase 0 preserved `accountsSchemaActive = false` and documented divergences between Rev 6 (`$W_{\max} = 26 + 27N$`, `+2` bucket overhead -> `161`) and committed `d1-write-accounting.ts` (`reserveCost(6)+reconcileCost(3)` -> `166`/`188`, `winAttemptMax` `36` vs `38`, `Stage 98` SSE omit, missing `model_account_eligibility` index spec, unbatched `settings.getNumber()` reads). Must be resolved in Phase 2A before flipping `accountsSchemaActive = true`.
3. **P0 — Unprovisioned Production Resources & Disabled Write Guard Seed:** `wrangler.toml` has `0000...` D1/KV placeholders, `[[ratelimits]]` is commented out, and `0002_seed_defaults.sql:64` seeds `security.d1_write_guard_enabled = 'false'`.
4. **P1 — Unfinished Flutter App (Stages 5–7 Missing):** Without Groups, Models, Routing, Usage, Alerts, Settings, or Backup UI, the Android app cannot fully administer a fresh RelayNest instance end-to-end.
5. **P1 — Usage Summary `?since=` Bug (`usage.repository.ts:305-352`):** Time-range filtering silently returns all-time totals for `provider`, `credential`, and `day` groupings.
6. **P2 — Destructive `generic_http` & Credential Test Health Mutation (`provider.service.ts`, `credential.service.ts`):** Direct `/test` calls against `generic_http` or transiently failing upstreams degrade providers or mark credentials `invalid` (requiring manual recovery).
7. **P2 — Strict `<` Pagination Ties (`usage.repository.ts:285`, `audit.repository.ts:33`):** Can skip same-millisecond events on page transitions.
8. **P2 — Hardware, Signing & Real Provider Unverified State:** Release APK signing, device `FLAG_SECURE`/Keystore behavior, live third-party LLM inference, live CF Analytics, and edge isolate crash SSE behavior lack direct runtime verification.

---

## 13. Final Feature Status Matrix

| Feature Name | Status | Source File Paths | Related Tests | Verification Evidence | Remaining Work |
|---|---|---|---|---|---|
| **Worker Bootstrap, Health & Session** | `COMPLETE AND VERIFIED` *(Worker runtime in CI/workerd)* | `backend/src/index.ts`, `container.ts`, `routes/health.routes.ts`, `routes/admin/session.routes.ts`, `services/{health,auth}.service.ts` | `backend/tests/workers/workerd-smoke.test.ts`, `admin-crud.test.ts`, `crypto-security.test.ts` | `857a37aa`: CI `48750851533` (`workerd` `4/4`, Node `48/48`) | Production deployment & live URL smoke test |
| **Admin (`rna_`) & Gateway (`rn_`) Auth** | `COMPLETE AND VERIFIED` *(in Node & workerd)* | `backend/src/middleware/auth.middleware.ts`, `services/auth.service.ts`, `utils/crypto.ts` | `crypto-security.test.ts`, `workerd-smoke.test.ts`, `admin-crud.test.ts` | CI `48750851533` & local Vitest PASS | Multi-device session revocation deferred post-v1 |
| **D1 Migrations `0001`–`0004` Schema** | `IMPLEMENTED BUT NOT FULLY VERIFIED` *(staging at `3e516f7a`; prod unprovisioned)* | `backend/migrations/0001_init.sql`..`0004_d1_write_budget.sql` | `migrations.test.ts`, `workerd-smoke.test.ts` | Node & `workerd` CI `48750851533` PASS; staging `48744659575` on `3e516f7a` | Provision & migrate production D1 (`relaynest-db`) |
| **AES-256-GCM Credential Encryption & CRUD** | `PARTIALLY IMPLEMENTED` | `backend/src/services/{encryption,credential,quota}.service.ts`, `routes/admin/credentials.routes.ts` | `crypto-security.test.ts`, `admin-crud.test.ts`, `workerd-smoke.test.ts` | CI `48750851533` PASS | Fix soft-error invalidation, add `/reencrypt` (`v1->v2`), add Account FK (`0005`) if approved |
| **API Key (`rn_`) Backend Lifecycle** | `PARTIALLY IMPLEMENTED` | `backend/src/routes/admin/keys.routes.ts`, `services/gateway-key.service.ts`, `repositories/keys.repository.ts` | `admin-crud.test.ts`, `phase22-hardening.test.ts` | CI `48750851533` PASS | Add `PATCH /admin/v1/keys/:id` for label/limit/enabled edits without rotation |
| **Provider Management & Discovery** | `PARTIALLY IMPLEMENTED` | `backend/src/routes/admin/providers.routes.ts`, `services/provider.service.ts`, `utils/ssrf.ts` | `admin-crud.test.ts`, `crypto-security.test.ts`, `adapters.test.ts` | Mocked CRUD & SSRF checks `48750851533` PASS | Guard `generic_http` `/test`, expose `last_failure_at`, add `reset-health`, test real providers |
| **Provider Adapters & Gateway Routing/Fallback** | `IMPLEMENTED BUT NOT FULLY VERIFIED` | `backend/src/adapters/*.ts`, `routes/{gateway,models}.routes.ts`, `services/{routing,fallback,execution}.service.ts` | `adapters.test.ts`, `routing-fallback.test.ts`, `phase22-hardening.test.ts`, `phase23-regression.test.ts` | Mocked `fetch` Node tests (`48/48`) PASS; live third-party providers `NOT VERIFIED — evidence unavailable.` | Test real OpenRouter/Groq/Gemini/Cerebras inference & quota headers on staging |
| **SSE Streaming Execution** | `IMPLEMENTED BUT NOT FULLY VERIFIED` | `backend/src/services/execution.service.ts`, `adapters/streaming.ts` | `phase22-hardening.test.ts`, `phase23-regression.test.ts`, `d1-write-budget-guard.test.ts` | Mocked SSE & remote D1 tests PASS; real 10-min Edge SSE `NOT VERIFIED — evidence unavailable.` | Test real upstream SSE in deployed Edge Worker |
| **Rate Limiting & Pre-Auth IP Guard** | `IMPLEMENTED BUT NOT FULLY VERIFIED` | `backend/src/services/rate-limit.service.ts`, `middleware/rate-limit.middleware.ts`, `repositories/rate-limit.repository.ts`, `wrangler.toml` | `rate-limit-and-budget.test.ts`, `phase22-hardening.test.ts`, `workerd-smoke.test.ts` | Node, `workerd`, & staging `RATE_LIMITER` (`48476748448`) PASS | Enable `[[ratelimits]]` binding in production `wrangler.toml` |
| **D1 Daily Write Budget Guard (`0004`)** | `IMPLEMENTED BUT NOT FULLY VERIFIED` | `backend/migrations/0004_d1_write_budget.sql`, `utils/{tracked-d1,d1-write-accounting}.ts`, `repositories/write-budget.repository.ts`, `services/{write-budget,cron}.service.ts` | `d1-write-budget-guard.test.ts` (`12`), `workerd-smoke.test.ts` (`4`) | `857a37aa` CI `48750851533` PASS; staging (`3e516f7a`, `48744659575`) PASS; real Edge `SIGKILL` & post-`cf410ff3` staging `NOT VERIFIED` | Enable `security.d1_write_guard_enabled = true` on deployment; verify on staging after `857a37aa` |
| **Usage Summary/Events, History, Hosting, Alerts, Audit** | `PARTIALLY IMPLEMENTED` | `backend/src/services/{usage,hosting-metrics,alerts,audit}.service.ts`, `repositories/{usage,audit,alerts}.repository.ts`, `routes/admin/{usage,dashboard,hosting,alerts,audit}.routes.ts` | `admin-crud.test.ts`, `rate-limit-and-budget.test.ts` | Local/Node tests PASS; live CF GraphQL `NOT VERIFIED — evidence unavailable.` | Fix `?since=` bug, composite pagination cursor, `/admin/v1/requests`, expose `worker_subrequests_daily`, test real CF GraphQL |
| **Settings & Backup/Restore** | `PARTIALLY IMPLEMENTED` | `backend/src/services/{settings,backup}.service.ts`, `routes/admin/{settings,backup}.routes.ts` | `admin-crud.test.ts`, `phase22-hardening.test.ts` | Mocked Node tests PASS | Optional encrypted `rnbackup1` export/import (deferred post-MVP) |
| **Account Architecture (`Provider->Account->Credential`, `0005_accounts.sql`)** | `DESIGN ONLY` *(`0005_accounts.sql` PLANNED — NOT CREATED)* | Local `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (Rev 6 + Phase 0 Reconciliation), `PHASE_A_SQLITE_PROTOTYPE_TEST.sql` | Local SQLite prototype (`9/9` cases pass locally; not integrated) | Active target is `0005_accounts.sql (PLANNED — NOT CREATED)` reconciled w/ `0004_d1_write_budget.sql` (`DESIGN ONLY`, `workerd`/runtime `NOT EXECUTED`; old `0004_accounts.sql` superseded) | Implement Phase 2A (`Phases B–H`) after Phase 1B |
| **Mobile Stage 0–4 (Android Shell, Auth, Dashboard, Keys, Providers/Creds)** | `IMPLEMENTED BUT NOT FULLY VERIFIED` *(in sibling repo `Tikala`)* | `Tikala/mobile/lib/{main,app/*,core/*,features/{auth,dashboard,keys,providers}/*}`, `mobile/android/*` | `Tikala/mobile/test/*` (`18` files, `111` tests) | CI Run `48562247495` (`111/111`, analyzer `0`, debug APK built); physical device & live backend E2E `NOT VERIFIED — evidence unavailable.` | Selectively commit Phase 0 aligned docs (dual-repo kept); test APK on physical device against deployed Worker |
| **Mobile Stage 5 (Groups, Models & Routing UI)** | `NOT IMPLEMENTED` | *Absent from `mobile/`* | *None* | *None* | Implement screens, controllers & tests after Phase 1B & Phase 2A (`0005_accounts.sql`, PLANNED — NOT CREATED) |
| **Mobile Stage 6 (Usage, Hosting, Alerts, Audit UI)** | `NOT IMPLEMENTED` | *Absent from `mobile/`* | *None* | *None* | Fix backend `?since=` bug + implement Stage 6 screens/tests |
| **Mobile Stage 7 (Settings, Backup/Restore, Diagnostics) & Release Signing** | `NOT IMPLEMENTED` | `Tikala/mobile/android/app/build.gradle.kts:27-31` | *None* | Release APK `NOT VERIFIED — evidence unavailable.` | Implement Stage 7 UI + provision release keystore & CI signing |
| **Production Worker/D1/KV Deployment** | `NOT IMPLEMENTED` | `backend/wrangler.toml:12-27` | *None* | `NOT VERIFIED — evidence unavailable.` | Provision CF resources/secrets & execute gated deploy after staging/E2E verification |
