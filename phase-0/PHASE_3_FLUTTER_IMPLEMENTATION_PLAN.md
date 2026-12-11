# RelayNest — Phase 3 Step 7: Flutter Implementation Plan

- **Project:** RelayNest ("One Gateway. Multiple AI Providers. Full Control.")
- **Date:** 2026-12-10
- **Status:** Draft Plan — **Implementation NOT started. Waiting for owner approval.**
- **Target Baseline:** Approved Phase 2 backend commit `67a99b8b81f90b216b7928f7f19e963e81f54e03`
- **Hard Scope Constraints (`docs/00-master-spec.md`, `docs/01-architecture.md` §6, `PROGRESS.md` §3):**
  - Management/control panel **only**: **NO AI chat UI, NO prompt composer, NO chat history, NO API playground**.
  - **NO provider API keys or Cloudflare tokens** stored in the APK or persisted in mobile storage.
  - **NO background services** or off-screen polling; manual refresh + foreground-only timer (`>= 30s`).
  - **NO heavy chart/analytics/ad SDKs**; minimal Flutter dependency footprint.
  - **NO local APK builds** on this Termux host (`flutter` / `dart` absent); automated analysis, `flutter test`, and signed release APK builds execute in GitHub Actions on a **dedicated new GitHub account + private repository** (per owner decision D9/D10).

---

## 0. Pre-Implementation Gate & Owner Decisions Required

Before Stage 1 begins, confirm with the owner:
1. **Backend Freeze vs Optional Gap Fixes:** Whether to keep Phase 2 commit `67a99b8` strictly untouched (using safe Flutter UI mitigations listed in `PHASE_3_BACKEND_GAP_ANALYSIS.md` §2.6) or approve a small pre-Phase-3 backend patch (e.g., `since` date filter on `usage_daily`, `generic_http` test guard, paginated `/admin/v1/requests`).
2. **Deployment & Test Target:** Whether to scaffold `mobile/` first against mocked HTTP fixtures + local `wrangler dev`, or deploy production Worker (`backend/wrangler.toml` D1/KV/secrets) before Stage 7 E2E testing (recommended sequence per `docs/10-roadmap.md` §3.5–3.7: build/test Flutter with mocks -> CI APK -> deploy production Worker -> live E2E acceptance test).
3. **Dedicated GitHub Account & Private Repo (D9/D10):** Owner creates the new dedicated GitHub account + private repo + release signing keystore secrets before Stage 0 CI validation.

---

## 1. Planned Flutter Stack & Dependencies (`docs/01-architecture.md` §10.3)

| Package | Purpose | Notes |
|---|---|---|
| `flutter` (SDK) | Cross-platform Android UI (Material 3, light + dark themes) | Target Android 8.0+ (`minSdk >= 26`, `allowBackup=false`) |
| `http` | Minimal REST client for `/health` and `/admin/v1/*` | Native `dart:io` sockets (bypasses browser CORS); supports timeouts & `X-Request-Id` |
| `flutter_secure_storage` | Android Keystore storage for owner `rna_` token & backend URL | Only credential stored on device (`docs/05-security.md` §12) |
| `provider` | Lightweight state management (`ChangeNotifier` stores) | Minimal boilerplate, easy widget-test mocking |
| `intl` | Timestamp, UTC date, and numeric formatting | Honest `observed_at` & reset-time display |
| `shared_preferences` *(optional, non-secret UI prefs only)* | Theme mode, foreground refresh interval, last cached dashboard JSON timestamp (`STALE` fallback) | Never stores `rna_`, `rn_`, or provider secrets; `allowBackup="false"` still enforced |
| `flutter_lints` (`dev`) | Static lint enforcement in CI (`flutter analyze`) | Zero heavy UI/chart/telemetry SDKs |

---

## 2. Staged Flutter Implementation Plan

### Stage 0 — Mobile Scaffold, Android Security Manifest & CI Pipeline
- **Features:**
  - Initialize `mobile/` Flutter project layout (`docs/01-architecture.md` §6, `docs/00-master-spec.md` §14).
  - Configure Android security settings: `android:allowBackup="false"`, `usesCleartextTraffic="false"` (with optional debug-only `network_security_config` for local `127.0.0.1` / `10.0.2.2` dev testing), original RelayNest geometric node icon (`docs/00-master-spec.md` §2), and optional `FLAG_SECURE` helper for one-time `rn_` reveal modal.
  - Create `.github/workflows/mobile-ci.yml` (`flutter pub get`, `flutter analyze`, `flutter test`, `flutter build apk --release` using encrypted keystore secrets).
- **Required Backend APIs:** None.
- **Dependencies:** Flutter SDK, `flutter_lints`, `flutter_secure_storage`, `http`, `provider`, `intl`.
- **Files/Modules Likely Created:**
  - `mobile/pubspec.yaml`, `mobile/analysis_options.yaml`
  - `mobile/android/app/src/main/AndroidManifest.xml` (`allowBackup="false"`)
  - `mobile/lib/main.dart`, `mobile/lib/app/app.dart`, `mobile/lib/app/theme.dart`, `mobile/lib/app/routes.dart`
  - `.github/workflows/mobile-ci.yml`
- **Testing Requirements:**
  - GitHub Actions runs `flutter analyze` and smoke widget test (`App` builds MaterialApp in light & dark themes, zero chat UI widgets present).
- **Potential Risks:**
  - GitHub Actions Flutter version drift (`subosito/flutter-action` pinned version needed for reproducibility).
  - Android release keystore setup & `key.properties` signing failure in CI if secret names mismatch.

---

### Stage 1 — Core API Client, Typed Models, Error Mapping & First-Run Auth Setup
- **Features:**
  - Secure credential repository (`flutter_secure_storage`) storing `backend_url` and `rna_` admin token (no password/registration screens).
  - URL validator (enforces `https://` in release builds; trims trailing `/`, blocks `/v1` or `/admin/v1` accidental suffix duplication).
  - Token input validator (`rna_` prefix, length `>= 16`).
  - Typed `RelayNestApiClient` handling:
    - `Authorization: Bearer rna_...` and `Content-Type: application/json`
    - Parsing `{ data: ... }` and `{ error: { code, message, type, param, retryable, retry_after_seconds, missing_features, details, request_id } }`
    - Capturing `x-request-id`, `x-ratelimit-limit/remaining/reset`, `retry-after`
    - Normalized error mapping (`401`, `403`, `409`, `413`, `422` field details, `429` cooldown banner, `503` D1/store unavailable, timeout/offline detection)
  - First-run **Connect / Setup** screen + Logout (clears secure storage).
- **Required Backend APIs:**
  - `GET /health` (`health.routes.ts:19`) — unauthenticated reachability/D1 check
  - `GET /admin/v1/session` (`session.routes.ts:11`) — verifies `rna_` token (`authenticated`, `role`, `app_version`, `environment`, `time`)
- **Dependencies:** `http`, `flutter_secure_storage`, `provider`.
- **Files/Modules Likely Created:**
  - `mobile/lib/core/security/secure_storage_service.dart`
  - `mobile/lib/core/api/api_client.dart`, `mobile/lib/core/api/api_exception.dart`
  - `mobile/lib/core/models/session_info.dart`, `health_status.dart`, `metric_envelope.dart`, `error_envelope.dart`
  - `mobile/lib/core/auth/auth_controller.dart`
  - `mobile/lib/features/auth/connect_screen.dart`
  - `mobile/lib/shared/widgets/confirm_dialog.dart`, `error_banner.dart`, `status_badge.dart`
- **Testing Requirements (`flutter test`):**
  - Mock `http.Client` tests verifying `/health` `200`/`503`, `/admin/v1/session` `200`/`401`/`429`/`503`, `422` field-error parsing, `X-Request-Id` extraction, URL normalization, `rna_` prefix validation, and token wipe on logout.
- **Potential Risks:**
  - User pasting `rn_` gateway key instead of `rna_` admin token -> guard upfront in form validation and map `401 unauthorized` clearly.
  - User pasting `https://.../v1` instead of root origin -> normalize origin cleanly before appending `/admin/v1/...`.

---

### Stage 2 — Dashboard, Connection Info Card, Navigation Shell & Offline Stale Cache
- **Features:**
  - Bottom/drawer navigation shell: Dashboard, Providers, Groups & Models, Keys, Usage & Hosting, Alerts & Settings (zero chat/prompt tabs).
  - **Dashboard Screen:**
    - **Connection Info Card:** Displays `gateway_base_url` (from `/admin/v1/dashboard`) with copy button + shortcut to API Keys.
    - **Health & Counts Summary:** Derived cleanly from returned arrays (`providers` healthy/degraded/cooldown/invalid/disabled, `credentials`, `models`, `keys` enabled/total) + `app_version` / `environment` from `/session`.
    - **Usage Today Card:** Shows `gateway_requests` vs `provider_attempts` (`attempt_success` / `attempt_failure`) separately, plus `tokens.provider_reported` vs `tokens.estimated` — every metric displays its `source`, `status` badge (`LOCALLY-OBSERVED`, `ESTIMATED`, `STALE`, `UNAVAILABLE`), `coverage`, and `observed_at` timestamp.
    - **Hosting Snapshot & Open Alerts Banner:** Quick link to Hosting & Alerts screens.
    - **Recent Requests List (up to 10):** `request_id`, `model_requested`, `model_resolved`, `status`, `http_status`, `attempts`, `error_code`, `duration_ms`, `created_at`.
  - **Manual Refresh & Foreground Auto-Refresh:** Configurable foreground timer (`>= 30s`, paused automatically via `WidgetsBindingObserver` when app leaves foreground).
  - **Offline / Error Resilience:** Caches last successful non-secret dashboard JSON locally with original fetch timestamp; displays prominent `STALE` banner when offline/failing without overwriting timestamps or showing `0`.
- **Required Backend APIs:**
  - `GET /admin/v1/dashboard` (`dashboard.routes.ts:18-158`)
  - `GET /health` (`health.routes.ts:19`)
- **Dependencies:** Stage 1 modules, `intl`, `shared_preferences`.
- **Files/Modules Likely Created:**
  - `mobile/lib/core/models/dashboard_data.dart`, `recent_request.dart`
  - `mobile/lib/core/utils/time_format.dart`, `stale_cache.dart`
  - `mobile/lib/features/dashboard/dashboard_controller.dart`, `dashboard_screen.dart`
  - `mobile/lib/features/dashboard/widgets/connection_info_card.dart`, `usage_today_card.dart`, `recent_requests_card.dart`
  - `mobile/lib/app/shell_screen.dart`
- **Testing Requirements (`flutter test`):**
  - Widget tests verifying all metric source/status labels (`locally_observed`, `estimated`, `unavailable`, `stale`), gateway-vs-attempt separation, offline cached `STALE` banner preserving original `observed_at`, and foreground lifecycle timer pause/resume.
- **Potential Risks:**
  - `dashboard` response shape differs from older `docs/07-monitoring.md` §6 mockups (full arrays instead of count objects, no `tokens_total`/`provider` on `recent_requests`) — unit tests must use fixtures matching `dashboard.routes.ts:78-156`.

---

### Stage 3 — RelayNest API Keys (`rn_`) Lifecycle Management
- **Features:**
  - List all RelayNest keys (masked only: `label`, `key_prefix...key_last4`, `enabled`/`revoked_at` status badge, `rate_limit_per_min` or `"Default"`, `created_at`, `last_used_at`).
  - **Create Key Dialog:** `label` + optional `rate_limit_per_min` (`1..1000` or default).
  - **One-Time Plaintext Reveal Sheet (`FLAG_SECURE` optional):** Displays `key` (`rn_...`) + unified Base URL (`gateway_base_url`) with Copy Key, Copy Base URL, Copy Snippet (`curl`/SDK config), and irreversible warning ("Shown only once — cannot be viewed again"). Plaintext wiped from controller state when dismissed.
  - **Rotate Key (with Confirmation Dialog):** Calls rotate endpoint, marks old key revoked, opens one-time reveal sheet for replacement key.
  - **Revoke Key (with Destructive Confirmation Dialog):** Calls revoke endpoint; immediately reflects revoked state.
  - UI note explaining in-place rename/limit edit requires rotation unless backend `PATCH /keys/:id` is added later.
- **Required Backend APIs:**
  - `GET /admin/v1/keys` (`keys.routes.ts:13`)
  - `POST /admin/v1/keys` (`keys.routes.ts:19`)
  - `POST /admin/v1/keys/:id/revoke` (`keys.routes.ts:28`)
  - `POST /admin/v1/keys/:id/rotate` (`keys.routes.ts:40`)
- **Dependencies:** Stage 1–2 modules.
- **Files/Modules Likely Created:**
  - `mobile/lib/core/models/gateway_key.dart`
  - `mobile/lib/features/keys/keys_controller.dart`, `keys_screen.dart`, `one_time_key_dialog.dart`
- **Testing Requirements (`flutter test`):**
  - Widget & unit tests covering: create -> one-time reveal -> copy -> state wipe on close; list masking (no full `rn_` string anywhere in widget tree after close); rotate confirmation + new key reveal; revoke confirmation + disabled state.
- **Potential Risks:**
  - Accidental double-tap on Create/Rotate causing duplicate key creation or `429` — disable submit button while request is in flight.

---

### Stage 4 — Providers, Masked Credentials & Per-Credential Quotas
- **Features:**
  - **Provider List & Detail/Form:**
    - Preset templates for owner's initial providers (`OpenRouter`, `Groq`, `Gemini`, `Cerebras`) pre-filling `base_url`, `adapter_type`, `auth_type`, plus full custom provider / `generic_http` form (`auth_header_name`, `request_path`, `extra_headers` key/value editor, `priority`, `timeout_ms` `1000..120000`, `fallback_enabled`, `enabled`).
    - Displays `health_status`, `consecutive_failures`, `circuit_open_until`, `last_error_code`, `last_health_check_at`.
    - Actions: Create, Edit, Enable/Disable, Delete (with cascade warning confirmation), Test Connection (disabled/warned for `generic_http` due to backend quirk in `generic-http.adapter.ts:221-227`), Fetch Remote Models helper (`/remote-models`).
  - **Credentials Panel (per provider):**
    - Add credential (`label`, `secret` obscured input, `enabled`) — secret immediately discarded from memory after `201`.
    - List shows `key_fingerprint` (`sha256:...`), `encryption_key_version`, `health_status`, `cooldown_until`, `last_used_at`, `last_error_code`, `last_tested_at` — **never** any secret.
    - Actions: Rename/Enable/Disable, **Reset Health (`reset_health: true`)** (critical recovery from `invalid` / `cooldown`), Test Credential (guarded for `generic_http`), Delete (with confirmation).
    - **Per-Credential Quotas (`GET /admin/v1/quotas`):** Displays each credential's `snapshots` separately (`metric`, `period`, `limit`, `remaining`, `reset_at` or `"Reset time not reported"`, `source`), or `"Quota not exposed by provider"` when `unavailable`. Never sums separate credentials!
- **Required Backend APIs:**
  - `GET/POST/PATCH/DELETE /admin/v1/providers`, `/providers/:id/test`, `/providers/:id/remote-models` (`providers.routes.ts`)
  - `GET/POST /admin/v1/providers/:providerId/credentials`, `PATCH/DELETE /admin/v1/credentials/:id`, `POST /admin/v1/credentials/:id/test`, `GET /admin/v1/quotas` (`credentials.routes.ts`)
- **Dependencies:** Stage 1–2 modules.
- **Files/Modules Likely Created:**
  - `mobile/lib/core/models/provider.dart`, `credential.dart`, `quota_status.dart`, `remote_model.dart`
  - `mobile/lib/features/providers/providers_controller.dart`, `providers_screen.dart`, `provider_form_screen.dart`, `provider_detail_screen.dart`
  - `mobile/lib/features/credentials/credentials_controller.dart`, `credential_tile.dart`, `add_credential_dialog.dart`
- **Testing Requirements (`flutter test`):**
  - Widget tests verifying: preset templates & validation errors (`409` duplicate name, `422` SSRF / `auth_header_name`), secret never echoed or cached in widget state after submit, credential masking, `reset_health` action, `generic_http` test guard, and non-additive `"Quota not exposed by provider"` rendering.
- **Potential Risks:**
  - `generic_http` `/test` endpoint mutating provider/credential health if called unintentionally — mitigate by hiding/disabling `/test` when `adapter_type == 'generic_http'`.
  - Unverified live provider URLs/paths for third-party providers until Stage 7 real-key testing.

---

### Stage 5 — Fallback Groups, Models, Capability Profiles & Routing Policy
- **Features:**
  - **Fallback Groups Manager:**
    - Create/edit/delete groups (`public_id` validated client-side `!= "auto"`, `display_name`, `required_capabilities` floor: `text_chat: true`, `streaming`, `params`, `roles`; `notes`, `enabled`).
    - Detail view (`GET /admin/v1/groups/:id`) showing all member models and warning on `422` `missing_features` when tightening capability floor.
  - **Model Manager:**
    - Filterable by provider or group (`GET /admin/v1/models?provider_id=&group_id=`).
    - Form with provider picker, group picker, `upstream_model_id` (with optional autofill from `GET /providers/:id/remote-models`), `display_name`, `cost_class` (`free` / `paid` / `unknown` default), `capabilities` checkboxes (`text_chat`, `streaming`, `params`: `temperature`, `top_p`, `max_tokens`, `stop`, `presence_penalty`, `frequency_penalty`, `seed`, `user`; `roles`), `context_length`, `max_output_tokens` (with explanatory helper that gateway requests specifying `max_tokens` require `max_output_tokens` to be set), and structured **`generic_http` JSON mapping editor** when parent provider uses `generic_http`.
    - Model availability test (`POST /admin/v1/models/:id/test`, disabled for `generic_http`).
  - **Routing Policy Screen (`GET/PATCH /admin/v1/routing`):**
    - `selection_strategy` (`priority`, `round_robin`, `least_recently_used`, `least_observed_usage`).
    - **`free_only` toggle** with **explicit confirmation dialog** when turning OFF (prevents accidental paid usage per `docs/00-master-spec.md` §0 Rule 6).
    - `auto_routing_enabled`, `max_total_attempts` (`1..5`, warning if `> 3` due to D1 write budget), `max_per_provider_attempts` (`1..2` on `857a37aa`; raised to **`1..5` with default `1`** once `0005_accounts.sql` / Phase 2A (`Phases B–F` in `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`) completes before Stage 5), `request_timeout_ms` (`5000..120000`), `cooldown_seconds`, `circuit_failure_threshold`, `circuit_window_seconds`, `circuit_cooldown_seconds`.
  - **Pre-Stage-5 Account Eligibility Controls *(Pending `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` Phases B–G)*:**
    - Model Form adds `eligibility_mode` (`all_accounts` | `selected_accounts`) + same-provider `allowed_account_ids` selector, rejecting empty `selected_accounts` client-side (`422` enforced server-side).
    - Routing UI & docs label Account-first selection (`1` slot per unique `account.id` per group/`auto` under `priority`, `round_robin`, `LRU`, `LOU`) and separated D1 budget targets (**Metric A:** `<= 25` D1 API calls via request `settings.listAll()` + `db.batch()` under Free `50` limit; **Metric B:** `guard=off` `<= 45/49` or `guard=on` `<= 47/51`; **Metric C:** proven gateway bound `W_max(N) = 26 + 27*N` + persistent `d1_write_budget_daily` `Reserve -> Reconcile` w/ `75%/85%/95%/98%/99.5%` thresholds & explicit account-wide Free limit note replacing frozen `container.ts:120` `gw*2 + att*4`; `meta.rows_written` runtime `NOT EXECUTED`).
- **Required Backend APIs:**
  - `GET/POST/PATCH/DELETE /admin/v1/groups`, `GET /admin/v1/groups/:id` (`groups.routes.ts`)
  - `GET/POST/PATCH/DELETE /admin/v1/models`, `POST /admin/v1/models/:id/test` (`models.routes.ts`)
  - `GET /admin/v1/providers/:id/remote-models` (`providers.routes.ts`)
  - `GET/PATCH /admin/v1/routing` (`routing.routes.ts`)
- **Dependencies:** Stage 1, Stage 4 providers data.
- **Files/Modules Likely Created:**
  - `mobile/lib/core/models/fallback_group.dart`, `model_config.dart`, `routing_policy.dart`
  - `mobile/lib/features/groups/groups_controller.dart`, `groups_screen.dart`, `group_detail_screen.dart`
  - `mobile/lib/features/models/models_controller.dart`, `models_screen.dart`, `model_form_screen.dart`
  - `mobile/lib/features/routing/routing_controller.dart`, `routing_screen.dart`
- **Testing Requirements (`flutter test`):**
  - Widget tests verifying `free_only = false` confirmation dialog, `max_total_attempts > 3` D1 write-budget warning, `422 missing_features` surfacing on group floor mismatch or model creation, `generic_http` metadata form requirement, and `auto` reserved `public_id` guard.
- **Potential Risks:**
  - `422` platform cap rejection when setting `request_timeout_ms` above verified `platform.max_request_duration_ms` — surface `error.message` clearly inline.

---

### Stage 6 — Usage Monitor, Hosting Monitor, Alerts & Audit Log
- **Features:**
  - **Usage Monitor:**
    - Tabbed views (`provider`, `account` *(added via `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` Phases B–E)*, `model`, `credential`, `day`) backed by `GET /admin/v1/usage/summary?group_by=...`, displaying historical `account_id: null` rows transparently as `legacy_unattributed` without fabrication.
    - **Honest labeling & gap handling:** Joins `provider_id`/`credential_id` to local provider/credential names (falling back to `"Deleted (<id>)"`); keeps `provider_*_tokens` vs `estimated_*_tokens` strictly separate; only offers `?since=` time filter on `model` tab (or labels `provider`/`credential`/`day` as all-time `usage_daily` aggregates unless backend adds `since` support).
    - **Attempt History Feed:** Paginated `GET /admin/v1/usage/events` (`limit`, `cursor`) showing `request_id`, `attempt_no`, `model_group_public_id`, `model_upstream_id`, `status`, `http_status`, `error_code`, `token_source`, tokens, `duration_ms`, `created_at` (with client-side filter over loaded pages + disclaimer that client-rejected `401`/`429` calls are not in D1).
  - **Hosting Monitor:**
    - Calls `GET /admin/v1/hosting` and manual refresh `POST /admin/v1/hosting/refresh`.
    - Separates Cloudflare metrics (`worker_requests`, `worker_errors`, `worker_cpu_p50_us`) from local D1 counter (`gateway_requests`), always-`unavailable` counters (`d1_rows_written`, `kv_operations`), and `temporary` in-memory counter (`isolate_pre_auth_diagnostic`).
    - Renders status badges (`CLOUDFLARE-REPORTED`, `LOCALLY-OBSERVED`, `UNAVAILABLE`, `STALE`, `TEMPORARY`), `coverage`, `observed_at`, `"Unverified — verify against Cloudflare docs"` indicator on `plan.*` when `verified == false`, and clickable link to `cloudflare_dashboard_url` (`https://dash.cloudflare.com/`).
  - **Alerts & Thresholds:**
    - List alerts (`GET /admin/v1/alerts?open=true|false`), filter Open vs All, Acknowledge (`POST /alerts/:id/ack`), Resolve (`POST /alerts/:id/resolve`).
    - Edit monotonic thresholds (`PATCH /admin/v1/alerts/thresholds`: `notice <= warning <= critical <= emergency <= limit`), clearly labelled as RelayNest warning thresholds.
  - **Audit Log Viewer:**
    - Paginated `GET /admin/v1/audit` showing `action`, `resource_type`, `resource_id`, `safe_metadata`, `created_at`.
- **Required Backend APIs:**
  - `GET /admin/v1/usage/summary`, `GET /admin/v1/usage/events` (`usage.routes.ts`)
  - `GET /admin/v1/hosting`, `POST /admin/v1/hosting/refresh` (`hosting.routes.ts`)
  - `GET /admin/v1/alerts`, `POST /admin/v1/alerts/:id/ack`, `POST /admin/v1/alerts/:id/resolve`, `PATCH /admin/v1/alerts/thresholds` (`alerts.routes.ts`)
  - `GET /admin/v1/audit` (`audit.routes.ts`)
- **Dependencies:** Stage 1–2, Stage 4 name lookup caches, `intl`.
- **Files/Modules Likely Created:**
  - `mobile/lib/core/models/usage_summary.dart`, `usage_event.dart`, `hosting_report.dart`, `alert_event.dart`, `audit_event.dart`
  - `mobile/lib/features/usage/usage_controller.dart`, `usage_screen.dart`, `usage_events_tab.dart`
  - `mobile/lib/features/hosting/hosting_controller.dart`, `hosting_screen.dart`
  - `mobile/lib/features/alerts/alerts_controller.dart`, `alerts_screen.dart`, `thresholds_dialog.dart`
  - `mobile/lib/features/audit/audit_screen.dart`
- **Testing Requirements (`flutter test`):**
  - Widget tests verifying `UNAVAILABLE` / `STALE` / `TEMPORARY` rendering (never `0` or `100% remaining`), separate `provider_reported` vs `estimated` token cards, monotonic threshold validation, alert ack/resolve state updates, and cursor pagination.
- **Potential Risks:**
  - `POST /admin/v1/hosting/refresh` returns `{ updated: false, reason: "Skipped refresh within..." }` within the 60s cooldown — surface the `reason` cleanly as an informational snackbar, not an error.

---

### Stage 7 — Settings, Non-Secret Backup/Restore, Diagnostics & End-to-End Acceptance
- **Features:**
  - **Settings Screen (`GET/PATCH /admin/v1/settings`):**
    - Mobile-local settings: Backend URL / Reconfigure Auth Token, App Theme (Light/Dark/System), Foreground Refresh Interval (`>= 30s` or manual-only), Clear Offline Cache, Logout.
    - Backend settings grouped cleanly across the 27 editable keys: Rate Limits (`gateway.default_rate_limit_per_min`, `gateway.daily_rate_limit_per_key`, `admin.*`), Body & Text Limits, Stream Timeouts (`stream_idle_timeout_ms`, `stream_max_duration_ms`, `min_attempt_budget_ms`), Token Estimation toggle, Metrics & Retention days, Security (`security.d1_write_guard_enabled`, `security.provider_host_allowlist` editor with public-suffix validation info), Plan Limits (`plan.workers`, `plan.d1`, `plan.kv` + `platform.max_*` verification editor).
    - Atomic save using `PATCH /admin/v1/settings` (`{ updates: { ...changedKeysOnly } }`).
  - **Backup & Restore Screen (`GET /admin/v1/backup/export`, `POST /admin/v1/backup/import`):**
    - Export non-secret JSON configuration (`schema_version: 2` per `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` Phase F; `schema_version: 1` on frozen `67a99b8b`, with `schema_version: 1` & `2` both supported on import) and share/save to device via OS file/clipboard sheet, explicitly noting no provider secrets, credential records, `credential -> account` bindings, or `rn_` hashes are exported (`credential_restore_supported: false`).
    - Import JSON with mandatory **Dry-Run Preview (`?dry_run=true`)** first, displaying counts (`providers_count`, `fallback_groups_count`, `models_count`, `has_routing_policy`, `settings_count`), handling `403` allowlist modification prompt (`allow_allowlist_change=true` checkbox with explicit security confirmation), then executing live import (`?dry_run=false`) after confirmation, and warning the owner to re-enter provider secrets and re-issue `rn_` keys.
    - Explicitly mark password-encrypted full backup (`rnbackup1`) as **Not implemented in backend v1** (no fake password prompt).
  - **Diagnostics & Safe Export (`GET /admin/v1/diagnostics`):**
    - Displays `app_version`, `environment`, binding flags (`d1_configured`, `kv_configured`, `edge_rate_limiter_bound`, `analytics_configured`), encryption active/available versions, `pre_auth_isolate_limiter` (`status: "temporary"`), plus a safe redacted diagnostic summary copy button (never containing `rna_`, `rn_`, or provider secrets).
  - **Production Deployment & Live E2E Acceptance (`docs/10-roadmap.md` §3.6–3.7, `docs/08-testing.md` §5):**
    - Owner-guided production Cloudflare provisioning (`wrangler d1 create`, `wrangler kv namespace create`, `wrangler secret put`, migrations `0001`–`0005`, `wrangler deploy`) — **NOT PROVISIONED / NOT DEPLOYED** without explicit Phase 5 approval.
    - Install CI-built release APK on Android device and verify all 14 E2E acceptance items (`docs/08-testing.md` §5) with real free-tier `OpenRouter`/`Groq`/`Gemini`/`Cerebras` keys.
- **Required Backend APIs:**
  - `GET/PATCH /admin/v1/settings` (`settings.routes.ts`)
  - `GET /admin/v1/backup/export`, `POST /admin/v1/backup/import` (`backup.routes.ts`)
  - `GET /admin/v1/diagnostics` (`diagnostics.routes.ts`)
- **Dependencies:** Stage 1–6 modules.
- **Files/Modules Likely Created:**
  - `mobile/lib/core/models/diagnostics.dart`, `backup_bundle.dart`
  - `mobile/lib/features/settings/settings_controller.dart`, `settings_screen.dart`, `allowlist_editor.dart`, `plan_limits_editor.dart`
  - `mobile/lib/features/backup/backup_controller.dart`, `backup_screen.dart`
  - `mobile/lib/features/diagnostics/diagnostics_screen.dart`
- **Testing Requirements (`flutter test` + E2E):**
  - Widget & integration tests covering: settings dirty-tracking & atomic `PATCH`, `422` public-suffix allowlist rejection display, backup export secret-non-leakage check, import dry-run -> `403` allowlist elevation prompt -> live import confirmation, offline stale behavior, and full verification that no chat UI exists anywhere in `mobile/`.
- **Potential Risks:**
  - Live provider API quirks (`OpenRouter`, `Groq`, `Gemini`, `Cerebras` headers/models/errors) discovered for the first time during Stage 7 real-key testing may require minor backend adapter adjustments after owner approval.
  - Lost release signing keystore prevents future APK upgrades (`docs/09-risks-decisions.md` R10) — keystore backup must be documented and verified offline.

---

## 3. STOP — Waiting for Owner Approval

Per Phase 3 Step 1 instructions:
- **No Flutter code, backend edits, migrations, or deployments have been executed.**
- Next action waits for the owner to review and explicitly approve:
  1. `PHASE_3_REPOSITORY_INSPECTION.md`
  2. `PHASE_3_API_CONTRACT.md`
  3. `PHASE_3_BACKEND_GAP_ANALYSIS.md`
  4. `PHASE_3_FLUTTER_IMPLEMENTATION_PLAN.md` (including Section 0 decisions)
