# RelayNest — Phase 3 Steps 5 & 6: Flutter Integration Feasibility & Backend Gap Analysis

- **Project:** RelayNest ("One Gateway. Multiple AI Providers. Full Control.")
- **Date:** 2026-12-10
- **Approved Baseline Audited:** Commit `67a99b8b81f90b216b7928f7f19e963e81f54e03` (`backend/` + `docs/` verified locally)

---

## 1. Flutter Integration Feasibility Matrix (Step 5)

| Proposed Flutter Feature | Existing Backend Support | Required API | Status |
|---|---|---|---|
| **Dashboard** | Full aggregated payload returned (`providers`, masked `credentials`+quotas, `keys`, `groups`, `models`, `routing`, `usage_today`, `recent_requests` [10], `hosting`, open `alerts`, `gateway_base_url`), plus health & version checks. App must compute aggregate provider/key counts client-side (`dashboard.routes.ts:78-156`) and merge `app_version`/`environment` from `/session`. | `GET /admin/v1/dashboard`, `GET /admin/v1/session`, `GET /health` | **VERIFIED** |
| **Login/Register** | No user signup, password login, JWT, or refresh tokens exist (`auth.service.ts:62-95`; intentionally excluded in `docs/00-master-spec.md:59,278-279`). Only static owner token (`rna_...`) verification via `GET /admin/v1/session`. Replaced in Flutter by a **First-Run Connect / Token Setup** screen (`flutter_secure_storage`). | `GET /admin/v1/session` *(Register/Login/Refresh: none)* | **NOT IMPLEMENTED** *(by v1 spec; token setup is **VERIFIED**)* |
| **API Key Management** | Create (`rn_` plaintext shown once), list masked (`key_prefix`, `key_last4`, `last_used_at`, `rate_limit_per_min`), revoke, and atomic rotate (`keys.routes.ts:13-44`). Missing `PATCH /admin/v1/keys/:id` to rename label or edit per-key limit without rotating. | `GET /admin/v1/keys`, `POST /admin/v1/keys`, `POST /admin/v1/keys/:id/revoke`, `DELETE /admin/v1/keys/:id`, `POST /admin/v1/keys/:id/rotate` | **VERIFIED** *(in-place edit: **NOT IMPLEMENTED**)* |
| **Provider Management** | Full CRUD, connection testing, and remote model discovery (`providers.routes.ts:17-70`), plus Credentials + Quotas (`credentials.routes.ts:17-61`), Fallback Groups (`groups.routes.ts`), and Models (`models.routes.ts`). Minor quirks: `generic_http` test degrades health; no provider `reset_health` endpoint (`admin.schema.ts:64-78`). | `GET/POST/PATCH/DELETE /admin/v1/providers`, `POST .../test`, `GET .../remote-models`, `/admin/v1/providers/:providerId/credentials`, `/admin/v1/credentials/:id*`, `/admin/v1/groups*`, `/admin/v1/models*` | **VERIFIED** *(live upstream provider calls **NOT VERIFIED**)* |
| **API Playground** | No admin-authenticated playground endpoint exists. `POST /v1/chat/completions` is strictly for external `rn_` gateway clients (`gateway.routes.ts:17-127`). Moreover, an in-app chat UI / prompt composer is **explicitly forbidden** by `docs/00-master-spec.md` §0 Rule 13, §5 (`lines 35, 272-275, 992`) and `docs/01-architecture.md:236`. Only safe connectivity tests (`.../test`) belong in Flutter. | None for admin app *(Gateway: `POST /v1/chat/completions` w/ `rn_`)* | **NOT IMPLEMENTED** *(Prohibited in Flutter by `00-master-spec.md`)* |
| **Streaming** | Backend supports SSE streaming on `POST /v1/chat/completions` (`stream: true`) for `openai_compatible` and `gemini` (`execution.service.ts:362-647`, `streaming.ts:46-327`, mocked tests only). None of `/admin/v1/*` streams; Flutter only manages streaming capability flags (`capabilities.streaming`) and timeouts (`stream_idle_timeout_ms`, `stream_max_duration_ms`). | Admin: none (`application/json`). Gateway: `POST /v1/chat/completions` (`stream: true`) | **PARTIALLY VERIFIED** *(mocked backend gateway SSE **VERIFIED**; live providers **NOT VERIFIED**; not used by admin UI)* |
| **Usage Analytics** | Grouped attempt/token summaries (`provider`, `model`, `credential`, `day`), paginated `usage_events`, per-credential `quotas`, and `hosting` metrics (`usage.routes.ts`, `credentials.routes.ts:57`, `hosting.routes.ts`). Gaps: `?since=` ignored for `provider`/`credential`/`day` (`usage.repository.ts:304-347`); summary returns IDs without display labels; `d1_rows_written`/`kv_operations` always `unavailable` (`hosting-metrics.service.ts:195-215`). | `GET /admin/v1/usage/summary`, `GET /admin/v1/usage/events`, `GET /admin/v1/quotas`, `GET /admin/v1/hosting`, `POST /admin/v1/hosting/refresh` | **PARTIALLY VERIFIED** |
| **Request History** | `gateway_requests` (client requests) is exposed **only** as the latest 10 items in `GET /admin/v1/dashboard` (`dashboard.routes.ts:48`), lacking `provider` and `tokens_total` (`usage.repository.ts:254-278`). No paginated `/admin/v1/requests` endpoint exists. `/admin/v1/usage/events` paginates provider attempts (`usage_events`), without server-side filter params. Rate-limited `429` / `401` calls and prompt/response contents are never stored in D1. | `GET /admin/v1/dashboard` (`recent_requests` max 10), `GET /admin/v1/usage/events` | **PARTIALLY VERIFIED** |
| **Settings** | Full settings read/atomic batch update across 27 keys (`settings.routes.ts:13-29`), routing policy (`routing.routes.ts`), alerts + thresholds (`alerts.routes.ts`), non-secret backup export/import (`backup.routes.ts`), audit log (`audit.routes.ts`), and diagnostics (`diagnostics.routes.ts`). Missing: password-encrypted backup (`rnbackup1`) and credential `v1->v2` re-encryption endpoint. | `GET/PATCH /admin/v1/settings`, `GET/PATCH /admin/v1/routing`, `GET /admin/v1/alerts`, `PATCH /admin/v1/alerts/thresholds`, `POST /admin/v1/alerts/:id/ack|resolve`, `GET/POST /admin/v1/backup/export|import`, `GET /admin/v1/audit`, `GET /admin/v1/diagnostics` | **VERIFIED** *(encrypted backup & key re-encryption: **NOT IMPLEMENTED**)* |

---

## 2. Detailed Gap Analysis (Step 6)

### 2.1 Missing Backend Endpoints
1. **Paginated Gateway Request History (`GET /admin/v1/requests` or `/usage/requests`) — `NOT IMPLEMENTED`**
   - *Evidence:* `backend/src/repositories/usage.repository.ts:254-278` (`getRecentRequests`) is only called by `dashboard.routes.ts:48` with hardcoded `limit = 10`. No route exposes older `gateway_requests` rows or filtering by `client_id`, `status`, or `model_requested`.
   - *Why it matters:* The Flutter Dashboard shows 10 recent requests, while deeper debugging of client-facing failures (`400`, `404`, `503`, `attempts = 0`) cannot paginate past 10 requests. (`GET /admin/v1/usage/events` only lists `usage_events`, which omits requests that failed before reaching a provider attempt!)
2. **Server-Side Filtering on `GET /admin/v1/usage/events` & `GET /admin/v1/audit` — `NOT IMPLEMENTED`**
   - *Evidence:* `usage.routes.ts:53-58` and `audit.routes.ts:12-36` accept only `limit` and `cursor`.
   - *Why it matters:* Inspecting all attempts for a specific `request_id`, `provider_id`, or `error` status from the phone forces client-side scanning of paginated batches, costing extra D1 reads and admin rate-limit calls.
3. **In-Place API Key Edit (`PATCH /admin/v1/keys/:id`) — `NOT IMPLEMENTED`**
   - *Evidence:* `keys.routes.ts:13-45` supports only create, revoke/delete, and rotate.
   - *Why it matters:* Changing a key's friendly `label` or `rate_limit_per_min`, or temporarily pausing a key without permanent revocation (`revoked_at`), currently requires rotating (which breaks external clients until they update the secret).
4. **Provider Manual Health / Circuit Reset (`POST /admin/v1/providers/:id/reset-health`) — `NOT IMPLEMENTED`**
   - *Evidence:* `CredentialUpdateSchema` (`admin.schema.ts:92`) supports `reset_health: true`, whereas `ProviderUpdateSchema` (`admin.schema.ts:64-78`) does not.
   - *Why it matters:* If a provider circuit opens (`circuit_open_until`), the owner cannot manually reset it without waiting or running `POST /providers/:id/test` (which fails for `generic_http` or if the test endpoint fails transiently).
5. **Encrypted Full Backup & Key Re-Encryption Endpoints — `NOT IMPLEMENTED`**
   - *Evidence:* `backup.routes.ts` only implements non-secret JSON export/import; `EncryptionService` (`encryption.service.ts:10-20`) supports reading `v1` and writing `v2`, but no `/admin/v1/credentials/reencrypt` endpoint exists (`docs/05-security.md:107-115,246-251`).
   - *Why it matters:* Non-secret backup restore leaves all credentials and `rn_` keys missing; key-version rotation (`v1 -> v2`) cannot re-encrypt older D1 rows from the mobile app.

### 2.2 Missing Authentication Capabilities
1. **No User Registration, Login, Refresh Tokens, or Per-Device Sessions — `NOT IMPLEMENTED` (by design)**
   - *Evidence:* `auth.service.ts:62-95` validates one static `OWNER_ADMIN_TOKEN_HASH` Worker secret (`rna_...`). `docs/00-master-spec.md:59,278-279` defers multi-user auth to post-v1.
   - *Why it matters:*
     - Flutter cannot implement a traditional email/password Login/Register flow or silent token refresh; it must use a **Connect / Setup** flow pasting the `rna_` token (and Worker URL) into Keystore-backed `flutter_secure_storage`.
     - If the phone is lost, revoking access requires rotating `OWNER_ADMIN_TOKEN_HASH` via `wrangler secret put` (no in-app remote session revocation).
2. **CORS Blocking (`403`) Prevents Flutter Web Client — `VERIFIED`**
   - *Evidence:* `cors.middleware.ts:13-21` rejects `OPTIONS` preflight with `403` and emits no `Access-Control-Allow-Origin`.
   - *Why it matters:* Native Android HTTP (`dart:io`) succeeds without CORS, but running Flutter Web (`flutter run -d chrome`) against the backend during development will fail unless an explicit dev/allowlist CORS configuration is added (intentionally avoided for security in `docs/05-security.md:220-224`).

### 2.3 Missing / Mismatched Response Fields & Code Bugs Affecting Flutter
1. **`GET /admin/v1/usage/summary` Silently Ignores `?since=` for `provider`, `credential`, `day` — `VERIFIED BUG/GAP`**
   - *Evidence:* `usage.routes.ts:29-49` parses `?since=<ms>` for all `group_by` modes, but `UsageRepository.summarizeUsage` (`usage.repository.ts:304-347`) queries `usage_daily` with **no date filter** when `groupBy` is `provider`, `credential`, or `day` (filtering `created_at >= ?` only when `groupBy === 'model'` at `line 349`).
   - *Why it matters:* Filtering Usage Analytics by time window (e.g., "Last 7 days") in Flutter would silently show misleading all-time totals on `provider`, `credential`, and `day` tabs!
2. **Phase 1 Doc vs Phase 2 Contract Mismatches (`VERIFIED`):**
   - `/usage/events` and `/audit` return `{ data: { items: [...], next_cursor } }`, while `/alerts` returns `{ data: [...] }` (`audit.routes.ts:35`, `usage.service.ts:51-54`, `alerts.routes.ts:27`) — neither matches `docs/03-api-contract.md:508`'s `{ data: [...], pagination: { next_cursor } }`.
   - `/admin/v1/session` does **not** return `gateway_base_url` (`session.routes.ts:14-20` vs `docs/03-api-contract.md:346`); Flutter must fetch `gateway_base_url` from `/admin/v1/dashboard`.
   - `/admin/v1/dashboard` returns full arrays instead of `{ total, enabled, ... }` count objects, omits `environment`, `app_version`, `last_health_check_at`, `last_metrics_refresh_at`, and top-level `stale`, and `recent_requests` lacks `provider` & `tokens_total` (`dashboard.routes.ts:78-156` vs `docs/07-monitoring.md:221-255`).
   - `ProviderDto` (`provider.service.ts:37-65`) omits `last_failure_at` added in migration `0003_circuit_window.sql`.
   - `HostingMetricsService.refreshFromCloudflareAnalytics()` (`hosting-metrics.service.ts:106`) saves `worker_subrequests_daily`, but `getHostingReport()` (`lines 149-151`) never surfaces it.
3. **`/usage/summary` Returns Unresolved IDs Only (`VERIFIED`):**
   - *Evidence:* `usage.repository.ts:330-346` returns `provider_id` / `credential_id` without provider `name` or credential `label`.
   - *Why it matters:* Flutter must join IDs against `/dashboard` or `/providers` data locally, and deleted providers/credentials (whose usage history survives per `docs/02-database.md:22`) will display raw IDs or `"Deleted (<id>)"`.
4. **Testing `generic_http` Providers Degrades Health & Raises False Alerts (`VERIFIED`):**
   - *Evidence:* `GenericHttpAdapter.testConnection` (`generic-http.adapter.ts:221-227`) always returns `ok: false`. `ProviderService.testConnection` (`provider.service.ts:342-365`) unconditionally marks the provider `degraded`, increments `consecutive_failures`, and raises a `provider_unavailable` alert; `CredentialService.testCredential` (`credential.service.ts:242-264`) marks the credential `invalid` (blocking it from routing!) and raises a `critical` alert!
   - *Why it matters:* If Flutter enables a "Test Connection" button on a `generic_http` provider or credential, tapping it will break routing for that credential (`health_status = 'invalid'`). Flutter must disable/hide `/test` for `generic_http` (or clearly warn and provide `reset_health`).
5. **Credential Test Failure Marks Credential `invalid` on Any Error (`VERIFIED`):**
   - *Evidence:* `credential.service.ts:242-249` sets `health_status: result.ok ? 'healthy' : 'invalid'` even if the test timed out or hit a `503`.
   - *Why it matters:* Flutter Credential Manager MUST expose the `PATCH /admin/v1/credentials/:id` `{ "reset_health": true }` action so the owner can recover a credential from `invalid` state.
6. **Strict `<` Cursor Pagination Edge Case (`PARTIALLY VERIFIED`):**
   - *Evidence:* `usage.repository.ts:285` and `audit.repository.ts:38` filter `WHERE created_at < ? ORDER BY created_at DESC, id DESC LIMIT ?`.
   - *Why it matters:* If two events share the exact same millisecond `created_at` across a page boundary, the next page (`created_at < cursor`) will skip the remaining same-ms row(s).
7. **Backup Import Limitations (`VERIFIED`):**
   - *Evidence:* `backup.service.ts:117-124,373-513` exports `gateway_client_labels` (read-only metadata) and accepts them in `BackupImportSchema`, but never restores API keys or encrypted credentials (`ON CONFLICT(id) DO UPDATE` only touches providers, groups, models, settings, and routing).
   - *Why it matters:* Flutter's Restore screen must explicitly warn the user that importing a non-secret backup requires manually re-entering provider API keys and creating new `rn_` gateway keys.

### 2.4 Unsupported / Excluded Flutter Features & Environment Limitations
- **AI Chat UI / Prompt Composer / API Playground:** Explicitly forbidden in `docs/00-master-spec.md:35,272-275,750,992` and `PROGRESS.md:50,186`.
- **Background Polling Services:** Forbidden by `docs/00-master-spec.md:284,752` and `docs/01-architecture.md:239`; refresh must be manual + foreground-only configurable timer (`>= 30s` or respecting `metrics.refresh_interval_seconds`).
- **Local Flutter / APK Build in This Environment:** `flutter` and `dart` are NOT installed locally and Android SDK is partial (`android-36` only, `PROGRESS.md:169`). All Flutter static analysis, widget tests, and APK builds must execute in GitHub Actions (`ubuntu-latest`), per owner decisions D9 & D10.
- **Live Upstream Provider Compatibility:** Real API responses/headers from `OpenRouter`, `Groq`, `Gemini`, and `Cerebras` remain **NOT VERIFIED** until Phase 3 owner keys are configured.

### 2.5 Security & Operational Concerns for Phase 3 Integration
1. **Production `wrangler.toml` Is Unprovisioned (`backend/wrangler.toml:12-27`):** Placeholder `database_id` (`0000...`), placeholder KV `id` (`0000...`), commented-out `PUBLIC_BASE_URL`, and commented-out `RATE_LIMITER`. Also, `[env.staging]` uses `RATE_LIMITER` `limit = 5, period = 10` (`lines 51-54`); if a low edge limit were used in production, parallel Flutter API calls on screen load could trigger `429`. Using `GET /admin/v1/dashboard` as the primary initial load plus `300/60` (`line 27`) avoids self-throttling.
2. **Mobile Token Exposure Risk:** `rna_` grants full admin control (`docs/09-risks-decisions.md` R15). Android APK must enforce `android:allowBackup="false"`, store only `rna_` + backend URL in `flutter_secure_storage` (Android Keystore), never store provider secrets, never cache plaintext `rn_` keys after the one-time reveal dialog closes, and enforce `HTTPS` in release builds (allowing `http://localhost` / `127.0.0.1` only for local dev testing).
3. **DNS Rebinding Limitation in Worker (`backend/src/utils/ssrf.ts:79-83`):** Worker `fetch()` cannot inspect post-DNS IP resolution; Flutter Settings UI should encourage configuring `security.provider_host_allowlist` for known provider hosts.
4. **D1 Write Guard & Retention Awareness:** Refreshing `/admin/v1/dashboard` costs 1 D1 write (`admin:global`); `POST /admin/v1/hosting/refresh` is throttled by `metrics.refresh_interval_seconds` (`60s` default); Flutter should honor `Retry-After` and avoid aggressive polling loops.

### 2.6 Summary of Recommended vs Mandatory Backend Changes Before/During Phase 3
- **Mandatory before production mobile testing (Deployment/Config, no code edits needed):**
  - Provision production Cloudflare D1 (`relaynest-db`) + KV (`KV`), apply migrations `0001`–`0003`, set `OWNER_ADMIN_TOKEN_HASH`, `CREDENTIAL_ENCRYPTION_KEY`, `PUBLIC_BASE_URL`, and verify `[[ratelimits]]` (`300/60s`) in `wrangler.toml` (`PROGRESS.md:17`, `docs/10-roadmap.md` §3.6).
- **Recommended additive backend fixes (require explicit owner approval since Phase 2 commit `67a99b8` is frozen):**
  1. Fix `UsageRepository.summarizeUsage` (`usage.repository.ts:304-347`) to apply `sinceMs` (`date >= utcDateString(sinceMs)`) for `day`, `provider`, and `credential` queries (currently silently ignored).
  2. Guard `ProviderService.testConnection` & `CredentialService.testCredential` for `generic_http` (return informative non-mutating result instead of marking `degraded`/`invalid` and raising false alerts).
  3. Add `GET /admin/v1/requests` (paginated `gateway_requests` ledger) and optional filter query params on `/usage/events` & `/audit` if deeper mobile history than the dashboard's 10 `recent_requests` is desired.
  4. Add `PATCH /admin/v1/keys/:id` (edit label/enabled/`rate_limit_per_min`), `reset_health` on `PATCH /admin/v1/providers/:id`, and `worker_subrequests_daily` in `getHostingReport()` if desired in v1.
  5. *(Optional, post-MVP per `docs/05-security.md`)*: Encrypted full backup (`rnbackup1`) and batched `v1 -> v2` credential re-encryption endpoint.

*Pre-Stage-5 Design Evolution & Phase 0 Alignment Note (`2026-12-11`): The owner locked the roadmap order: Phase 0 (sync/alignment) -> Phase 1B (backend fixes) -> Phase 2A (Account Architecture `0005_accounts.sql` — renumbered from `0004_accounts.sql` because `857a37aa` merged `0004_d1_write_budget.sql`) -> Phase 3 (Flutter Stages 5–7). Note that `857a37aa` ALREADY shipped `0004_d1_write_budget.sql`, `WriteBudgetService`, `TrackedD1Database`, and `d1-write-accounting.ts` (replacing frozen `container.ts:120` `gw*2 + att*4`, with `accountsSchemaActive` still `false`). The authoritative Phase 2A design (`0005_accounts.sql`, Account circuits w/ half-open probe leases, `/v1/models` usable-path checks & KV invalidation, `SUM/GROUP BY` usage, separated D1 metrics `Metric A <= 25`, `Metric B <= 45/49 [guard=off]` / `<= 47/51 [guard=on]`, proven `W_max(N)` bounds & `d1-write-accounting.ts` reconciliation notes, trigger+batch safe deletion verified `9/9` locally via `PHASE_A_SQLITE_PROTOTYPE_TEST.sql`, `1`-slot-per-Account routing fairness, Backup `v2`, and 9-case connection tests) is specified in `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (**Revision 6 + Phase 0 Reconciliation**, **`DESIGN ONLY — NOT CREATED`**).*
