# RelayNest — Next Implementation Plan & Dependency Roadmap

- **Plan Date:** 2026-12-11 *(Updated for Phase 0 Completion & Locked Owner Sequence)*
- **Status:** **PHASE 0 COMPLETE (Docs Only — Awaiting Owner Diff Confirmation & Phase 1B Approval; Zero runtime code edits, migrations, commits, pushes, or deployments executed.)**

---

## 1. Current Technical Baseline

- **Backend (`HAVENORA1/RelayNest`, `main` `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca`):**
  - Migrations `0001`–`0004` (`18` tables incl. `0004_d1_write_budget.sql`), Hono API (`/health`, `/v1/*`, `/admin/v1/*`), 6 adapters, AES-256-GCM credentials, SSRF guards, atomic D1/edge rate limits, and D1 Daily Write Budget Guard (`TrackedD1Database` + `.first()` delegation + conservative `.batch()` rollback/ambiguous error handling; `accountsSchemaActive` currently `false`).
  - CI Run `48750851533`: `pnpm typecheck` PASS, `48/48` Node PASS, `4/4` `workerd` PASS, `wrangler deploy --dry-run` PASS (`576.90 KiB`).
- **Mobile (`HAVENORA1/Tikala`, `main` `8e9979af99308d2d123fa9ed6cb1a96627a9fc31` / code `3c0123808dd15e8a34b7328fc5ee1b2db7e05930`):**
  - Stages 0–4 + Safety Follow-Up complete (`ConnectScreen`, `DashboardScreen`, `ApiKeysScreen`, `ProvidersScreen`/`CredentialsScreen`, Keystore storage, `FLAG_SECURE` bridge, async-safe clipboard clearing).
  - CI Run `48562247495`: Flutter `3.50.2`, `flutter analyze --fatal-infos` (`0` issues), `111/111` tests PASS, `app-debug.apk` built. Stages 5–7 **NOT STARTED**; release signing unconfigured.
- **Public Audit Docs (`HAVENORA1/relaynest-review-docs`, `main` `86a4f0dd41147dee5d9992a177e520d34d0db26f`):** Mirrors `docs/audit/` cleanly.
- **Account Architecture (`0005_accounts.sql`):** **DESIGN ONLY (`NOT CREATED`)** — Revision 6 + Phase 0 Reconciliation (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`).
- **Production Environment:** **NOT PROVISIONED AND NOT DEPLOYED.**

---

## 2. Immediate Blockers & Remaining Prerequisites

1. *(Resolved in Design by Phase 0):* `0004_accounts.sql` renumbered to **`0005_accounts.sql`** (`DESIGN ONLY — NOT CREATED`), and Rev 6 vs `0004_d1_write_budget.sql` (`d1-write-accounting.ts`) differences documented cleanly without changing code.
2. **Backend `?since=` Bug & Integration Gaps (Phase 1B Next):** `GET /admin/v1/usage/summary` ignores `?since=` for `provider`/`credential`/`day`; `generic_http` `/test` degrades health on backend; strict `< created_at` cursor skips millisecond ties; prod `wrangler.toml` holds `0000...` IDs.
3. **Uncommitted Phase 0 Doc Edits:** Dual-repo docs synced locally (`PHASE_0_COMPLETION_REPORT.md` + updated root/Phase A/`03-api-contract`/`audit` docs) await owner diff confirmation before pushing to `HAVENORA1/RelayNest`, `HAVENORA1/Tikala`, and `HAVENORA1/relaynest-review-docs`.

---

## 3. Recommended Next Task

**Phase 1B — Targeted Backend Correctness Fixes & Admin API Readiness** *(following Phase 0 completion & owner approval)*.

---

## 4. Why This Task Must Come Next

1. Fixes real data correctness bugs (`?since=`, strict `<` cursor ties, destructive `generic_http` `/test`) before Phase 2A builds Account Architecture atop those repositories/services and before Flutter Stages 5–7 consume them.
2. Completes additive admin endpoints (`GET /admin/v1/requests`, `PATCH /admin/v1/keys/:id`, `POST /admin/v1/providers/:id/reset-health`, `last_failure_at`, `worker_subrequests_daily`) cleanly once so Stages 5–7 need no backend retrofit.
3. Preserves `Phase 0 -> Phase 1B -> Phase 2A (0005_accounts.sql) -> Phase 3 (Stages 5–7)` dependency order approved by the owner.

---

## 5. Dependencies Overview *(Owner-Approved Locked Order)*

```
Phase 0 (COMPLETE: Dual-Repo Sync Verified + Docs Aligned + 0005 Renumber + Contract Notes)
   └──> Phase 1B (Targeted Backend Bug Fixes & Admin API Readiness)
            └──> Phase 2A (Account Architecture 0005_accounts.sql, Phases B–H + d1-write-accounting Reconciliation)
                     └──> Phase 3 (Flutter Stages 5, 6, 7 — Account-Aware UI + Full Control Plane)
                              └──> Phase 4 (Staging Re-Verification w/ Real AI Keys + Release Signing + Physical Device E2E)
                                         └──> Phase 5 (Production Provisioning & Deployment — SEPARATE EXPLICIT APPROVAL GATE)
```

---

## 6. Implementation Phases (Detailed Specification)

### Phase 0 — Repository Synchronization, Docs Alignment & Migration Renumbering *(COMPLETE — `2026-12-11`)*
- **Objective:** Keep separate dual repositories (`HAVENORA1/RelayNest` + `HAVENORA1/Tikala`) and local workspace intact, align stale docs with `857a37aa` / `8e9979af` (`3c012380`) / `86a4f0dd`, renumber `0004_accounts.sql` -> `0005_accounts.sql` (`NOT CREATED`), reconcile Rev 6 with committed `0004_d1_write_budget.sql` & `d1-write-accounting.ts`, and verify API envelopes.
- **Completed Deliverables:** `PHASE_0_COMPLETION_REPORT.md`, renumbered Phase A & Phase 3 docs (`0005_accounts.sql`), reconciled `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (`§§2.4, 5.5`), aligned `docs/03-api-contract.md` (§7.4), aligned `README.md`, `HANDOFF.md`, `PROJECT_CONTEXT.md`, `PROGRESS.md`, `VERIFICATION_STATUS.md`, and aligned `docs/audit/*`. Zero runtime code or SQL migrations altered; `docs/00-master-spec.md` SHA-256 unchanged (`cd563628...`).
- **Owner Approval Gate Remaining:** Confirm final Phase 0 diff prior to any `git commit` / `git push`, then authorize **Phase 1B**.

---

### Phase 1B — Targeted Backend Bug Fixes & Stage 5–7 API Readiness
- **Objective:** Resolve confirmed correctness bugs in `HAVENORA1/RelayNest` (`857a37aa`) before Mobile Stages 5–7 depend on those endpoints.
- **Exact tasks:**
  1. Fix `UsageRepository.summarizeUsage` (`backend/src/repositories/usage.repository.ts:305-352`) to apply `sinceMs` (`WHERE date >= ?` via `utcDateString(sinceMs)`) on `day`, `provider`, and `credential` queries.
  2. Guard `ProviderService.testConnection` (`provider.service.ts`) & `CredentialService.testCredential` (`credential.service.ts`) so `generic_http` returns an explicit unsupported non-mutating result without degrading health or raising false alerts; distinguish transient `503`/timeout from `401/403` auth rejection before marking a credential `invalid`.
  3. Upgrade `UsageRepository.listUsageEvents` & `AuditRepository.list` cursors from `created_at < ?` to composite `(created_at < ? OR (created_at = ? AND id < ?))` (and optionally support `?status=`, `?provider_id=`, `?request_id=`).
  4. Add high-value Stage 5–7 admin endpoints: `GET /admin/v1/requests` (paginated `gateway_requests`), `PATCH /admin/v1/keys/:id` (edit label/enabled/`rate_limit_per_min`), `POST /admin/v1/providers/:id/reset-health`, surface `last_failure_at` in `ProviderDto`, and surface `worker_subrequests_daily` in `HostingMetricsService.getHostingReport()`.
- **Expected source files:** `backend/src/repositories/{usage,audit,keys,providers}.repository.ts`, `backend/src/services/{usage,provider,credential,gateway-key,hosting-metrics}.service.ts`, `backend/src/routes/admin/{usage,keys,providers,requests}.routes.ts`, `backend/src/schemas/admin.schema.ts`, `backend/tests/*`.
- **Dependencies:** Phase 0 completed; owner approval to evolve backend past `857a37aa`.
- **Acceptance criteria:** `?since=` accurately filters all 4 `group_by` variants; `generic_http` `/test` causes `0` D1 health mutations; same-ms pagination drops `0` rows; new endpoints honor `rna_` auth, `admin:global` rate limit, audit logging, and strict `zod` validation.
- **Required tests:** Extend `admin-crud.test.ts` & `phase23-regression.test.ts`; run `pnpm typecheck`, `pnpm test`, `pnpm test:workers`, and `wrangler deploy --dry-run`.
- **Risks:** Breaking Stage 1–4 Flutter deserializers if existing field names change instead of adding strictly optional fields/endpoints.
- **Rollback considerations:** Backward-compatible additive fixes; clean `git revert` on `fix/*` branch prior to merge.
- **Owner approval required:** **Yes** (backend code & API contract change approval).

---

### Phase 2A — Account Architecture Migration & Backend Implementation (`0005_accounts.sql`, Phases B–H)
- **Objective:** Implement `Provider -> Account -> Credential` hierarchy per approved Revision 6 Phase A Design cleanly atop `0004_d1_write_budget.sql`.
- **Exact tasks:**
  1. Create `backend/migrations/0005_accounts.sql`: `accounts` table (`half_open_probe_token`, `half_open_probe_expires_at`), rebuild `credentials` with `ON DELETE RESTRICT` + composite `(account_id, provider_id)` FK + 1:1 synthetic legacy backfill `acct_leg_<credId>`, add `models.eligibility_mode` (`all_accounts` | `selected_accounts`) + `model_account_eligibility` + SQLite triggers guarding zero-account / cross-provider invariants, add `account_id`/`account_bucket` attribution columns on `usage_events`, `usage_daily`, and `quota_snapshots`.
  2. Implement `AccountsRepository`, `AccountsService`, `/admin/v1/accounts*`, atomic account deletion/reassignment within same provider, and `PATCH /admin/v1/routing` support for `max_per_provider_attempts: 1..5` (default kept `1`).
  3. Implement Account-level atomic circuit breaker + single-Worker half-open probe leases (`FallbackService` / `ExecutionService`), Account-first round-robin, and matching `listPublicModels` vs `resolveCandidates` eligible credential+account checks + KV invalidations.
  4. Reconcile `d1-write-accounting.ts` & `WriteBudgetService` atop committed `0004_d1_write_budget.sql` (resolve `winAttemptMax` `36` vs `38`, `N=0` `19` vs `12`, `Stage 98` SSE heartbeat reserve, `TABLE_INDEX_SPECS.model_account_eligibility`, shared `settings.listAll()` Metric A batching, and do **not** recreate `d1_write_budget_daily` inside `0005_accounts.sql`), then flip `accountsSchemaActive: true`.
- **Expected source files:** `backend/migrations/0005_accounts.sql`, `backend/src/repositories/{accounts,credentials,models,routing,usage,providers}.repository.ts`, `backend/src/services/{accounts,credential,routing,fallback,execution,quota,usage,write-budget,backup}.service.ts`, `backend/src/routes/admin/{accounts,models,dashboard}.routes.ts`, `backend/src/utils/d1-write-accounting.ts`, `backend/tests/*`.
- **Dependencies:** Phase 0 (`0005` renumber) + Phase 1B + explicit Phase 2A authorization.
- **Acceptance criteria:** Zero ciphertext corruption on `credentials` (`buildAad(providerId, credentialId)` unchanged); Account A failure isolates from Account B; concurrent half-open probe permits strictly 1 Worker lease; `selected_accounts` never left empty under concurrency; D1 write-budget telemetry passes under max attempts.
- **Required tests:** Unit + concurrency integration tests (`node:sqlite`), `PHASE_A_SQLITE_PROTOTYPE_TEST` equivalence in `migrations.test.ts` + `workerd-smoke.test.ts`, and Staging D1 migration `0005` + batch/trigger test before merging to `main`.
- **Risks:** Table rebuild on `credentials` in SQLite requires strict `FOREIGN KEY` ordering; irreversible schema migration without a reverse dump.
- **Rollback considerations:** Test `0005_accounts.sql` against `relaynest-db-staging` backup/snapshot first; export pre-migration D1 SQL dump before running on staging/production.
- **Owner approval required:** **Yes** (explicit Phase A Revision 6 -> Phases B–H authorization + Staging migration approval).

---

### Phase 3 — Flutter Android App Stages 5, 6 & 7 (`mobile/`)
- **Objective:** Complete all remaining administrative screens in Flutter so the Android app covers 100% of the RelayNest backend control plane without adding forbidden chat UIs or background polling services.
- **Exact tasks:**
  1. **Stage 5 (Routing, Groups & Models):** Add typed DTOs, `RelayNestApiClient` methods, controllers, and screens for Fallback Groups (`/admin/v1/groups*` + capability floors), Models (`/admin/v1/models*` + availability `/test` + Account eligibility if Phase 2A precedes Stage 5), and Routing Policy (`/admin/v1/routing`).
  2. **Stage 6 (Monitoring & Alerts):** Add Usage Analytics screen (`group_by=provider|model|credential|day` + `?since=` filter using resolved names), paginated Gateway Requests (`/admin/v1/requests`) & Attempt Events (`/admin/v1/usage/events`), Hosting Monitor (`MetricEnvelope` honest labels + D1 daily write budget gauge from guard status), Alerts (`ack`/`resolve` + thresholds), and read-only Audit viewer.
  3. **Stage 7 (Settings, Non-Secret Backup/Restore & Diagnostics):** Add Settings editor (`provider_host_allowlist`, `d1_write_guard_enabled`, rate limits, stream timeouts, retention), Backup Export/Import (`allowAllowlistChange` confirmation + explicit warning that secrets/`rn_` keys are excluded), and Diagnostics screen (`/admin/v1/diagnostics`). Also add Stage 3 `PATCH /keys/:id` edit modal & Provider manual circuit reset button if Phase 1B added them.
- **Expected source files:** `mobile/lib/core/api/api_client.dart`, `mobile/lib/core/models/*.dart`, `mobile/lib/app/{app,routes}.dart`, `mobile/lib/features/{groups,models,routing,usage,hosting,alerts,audit,settings,backup,diagnostics}/*`, `mobile/test/*`.
- **Dependencies:** Phase 0; Phase 1B (`?since=` & optional endpoints); Phase 2A decision (determines whether Stage 4/5 UI shows Accounts).
- **Acceptance criteria:** Zero analyzer warnings/infos (`flutter analyze --fatal-infos`); zero forbidden chat/prompt UIs or background timers; full unit & widget test coverage per new controller/screen; debug APK builds in CI.
- **Required tests:** Extend `mobile/test/core/*` and `mobile/test/features/*`, keep existing 111 tests green, pass `flutter test` & `flutter build apk --debug` in `.github/workflows/mobile-ci.yml`.
- **Risks:** Payload drift vs `docs/03-api-contract.md` if developers code from Phase 1 docs rather than actual `backend/src/routes/admin/*.ts` responses.
- **Rollback considerations:** Feature-scoped Flutter PRs cleanly revertible without touching backend or D1.
- **Owner approval required:** **Yes** (Stage-by-stage approval matching Stage 0–4 workflow).

---

### Phase 4 — Staging Re-Verification (Real Providers), Android Release Signing & E2E Hardware Testing
- **Objective:** Eliminate all mocked-only blind spots: verify `857a37aa` + new backend changes, real third-party LLM inference, signed Android APK build, and physical phone hardware security.
- **Exact tasks:**
  1. **Staging Worker Sync & Real Upstream Testing:** Deploy updated backend to `relaynest-staging`, apply any new migrations (`0005` if built), enable `security.d1_write_guard_enabled = true`, configure test API keys for OpenRouter, Groq, Gemini, and Cerebras (plus `CF_ANALYTICS_TOKEN` & `CF_ACCOUNT_ID`), and run live non-stream + SSE `/v1/chat/completions`, `/remote-models`, quota header parsing, and CF GraphQL refresh.
  2. **Android Release Signing Config:** Add release keystore signing wiring (`key.properties` / env vars in `mobile/android/app/build.gradle.kts`, never committed!) and CI release job (`flutter build apk --release`).
  3. **Physical Android Hardware E2E:** Install APK on Android 8.0+ (`minSdk >= 26`) device, connect to `relaynest-staging` over HTTPS, verify Android Keystore persistence across app restarts, verify `FLAG_SECURE` blocks screenshots/App Switcher preview on key reveal & credential entry, verify 60s clipboard clear on real OS clipboard, and exercise end-to-end provider -> group -> model -> `rn_` key -> gateway inference -> dashboard/usage view.
- **Expected source files:** `mobile/android/app/build.gradle.kts`, `.github/workflows/mobile-ci.yml`, staging E2E verification report (`docs/audit/` or verification report).
- **Dependencies:** Phases 1B, 3 (and 2A if chosen), owner-supplied temporary staging provider keys & Android release keystore secrets.
- **Acceptance criteria:** Zero mocked-only claims left for OpenRouter/Groq/Gemini/Cerebras/CF Analytics/Android hardware; signed release APK installs cleanly; `FLAG_SECURE` & Keystore pass physical device tests; staging D1 ledger accurately reconciles real upstream non-stream and SSE requests.
- **Required tests:** Automated staging smoke suite + manual physical-device hardware security checklist + CI `flutter build apk --release`.
- **Risks:** Rate limits or quota depletion on free-tier staging provider keys; Android OEM clipboard/screenshot nuances.
- **Rollback considerations:** Revoke staging provider test keys and clean test records (`createdKeyIds`/`createdProviderIds`-scoped) on `relaynest-db-staging` without touching prod.
- **Owner approval required:** **Yes** (explicit staging secrets provisioning & release keystore setup).

---

### Phase 5 — Production Provisioning & Go-Live Deployment *(Strict Separate Gate)*
- **Objective:** Provision clean production Cloudflare infrastructure and deploy verified RelayNest Worker + deliver signed production Android APK.
- **Exact tasks:**
  1. Create production Cloudflare D1 (`relaynest-db`) and KV namespace (`KV`), populate real IDs, `PUBLIC_BASE_URL`, `CF_ACCOUNT_ID`, and `[[ratelimits]]` (`300 / 60s`) in `backend/wrangler.toml`.
  2. Provision production Worker secrets via `wrangler secret put`: `OWNER_ADMIN_TOKEN_HASH` (fresh prod `rna_` hash), `CREDENTIAL_ENCRYPTION_KEY` (32-byte base64), optional `CF_ANALYTICS_TOKEN`.
  3. Apply D1 migrations (`0001..0004` / `..0005`) to production `relaynest-db` and explicitly enable `security.d1_write_guard_enabled = true` + populate `security.provider_host_allowlist` for defense-in-depth against DNS rebinding.
  4. Deploy production Worker (`wrangler deploy`), run non-destructive smoke tests (`/health`, `/admin/v1/session`, `/admin/v1/dashboard`), then connect owner's signed Android release APK.
- **Expected source files:** `backend/wrangler.toml`, `docs/10-roadmap.md` production checklist, deployment verification report.
- **Dependencies:** Phase 4 passed; **explicit separate owner approval for production deployment**.
- **Acceptance criteria:** All health, auth, rate-limiter, KV, and D1 write-budget checks pass on live production Worker; zero secrets committed to git.
- **Required tests:** Live non-destructive smoke tests on `https://<worker>.<subdomain>.workers.dev` (`/health` `200`, unauth `/admin/v1/session` `401`, auth `/admin/v1/session` `200`, `403` `OPTIONS`).
- **Risks:** Irreversible production data issues if migrations or secrets mismatch; account-wide Cloudflare Free 100k/day D1 write exhaustion if multiple apps share the same Cloudflare account.
- **Rollback considerations:** `wrangler rollback` for Worker code; D1 Time Travel / pre-deploy export for database state.
- **Owner approval required:** **YES — STRICT SEPARATE OWNER APPROVAL REQUIRED BEFORE ANY PRODUCTION PROVISIONING OR DEPLOYMENT.**

---

## 7. Backend Tasks

- **Phase 1B Correctness Fixes:** Apply `sinceMs` date filtering for `day`/`provider`/`credential` in `UsageRepository.summarizeUsage` (`usage.repository.ts:305-352`), protect `ProviderService.testConnection` & `CredentialService.testCredential` from marking `generic_http` or transient timeouts `invalid`, and switch `usage_events` & `audit_events` to `(created_at < ? OR (created_at = ? AND id < ?))` cursors.
- **Phase 1B Additive Endpoints:** Implement `GET /admin/v1/requests`, `PATCH /admin/v1/keys/:id`, `POST /admin/v1/providers/:id/reset-health`, expose `ProviderRow.last_failure_at` in `toProviderDto`, and expose `worker_subrequests_daily` in `HostingMetricsService.getHostingReport()`.
- **Phase 2A Account Architecture (if authorized):** Implement `AccountsRepository`, `AccountsService`, `/admin/v1/accounts*`, same-provider credential reassignment, Account circuit breaker + single-Worker half-open probe leases, Account-first round-robin, and set `accountsSchemaActive: true` in `d1-write-accounting.ts`.

---

## 8. Database Migration Tasks

- **Applied Baseline:** `0001_init.sql`, `0002_seed_defaults.sql`, `0003_circuit_window.sql`, `0004_d1_write_budget.sql` (`HAVENORA1/RelayNest` `857a37aa`).
- **Completed Phase 0 Renumbering:** Superseded draft filename `0004_accounts.sql` has been replaced by **`backend/migrations/0005_accounts.sql (PLANNED — NOT CREATED)`** across `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` and related docs (do not create or apply `0005_accounts.sql` until Phase 2A is authorized).
- **`0005_accounts.sql` Tasks:** Create `accounts` table + lease columns + unique/circuit indexes, rebuild `credentials` (`ON DELETE RESTRICT` + composite `(account_id, provider_id)` FK + 1:1 synthetic legacy backfill `acct_leg_<credId>`), add `models.eligibility_mode` + `model_account_eligibility` + SQLite safety triggers, add `account_id` / `account_bucket` attribution columns, and verify `PRAGMA foreign_key_check` cleanly in Node, `workerd`, and Staging D1.

---

## 9. Flutter Tasks (`mobile/`)

- **Stage 5 (Routing, Groups & Models):** Add DTOs, API client methods, controllers, and Material 3 UI for `/admin/v1/groups*`, `/admin/v1/models*` (+ availability test + Account eligibility if Phase 2A runs first), and `/admin/v1/routing`.
- **Stage 6 (Monitoring, Alerts & Audit):** Add Usage Analytics (`provider`, `model`, `credential`, `day`, `?since=`), paginated Requests/Events viewer, Hosting Monitor (honest `MetricEnvelope` badges + D1 guard usage meter), Alerts ack/resolve & thresholds, and Audit Log screen.
- **Stage 7 (Settings, Backup/Restore, Diagnostics & Release Signing):** Add Settings editor, Backup Export/Import (`allowAllowlistChange` prompt + clear exclusion notice for secrets/`rn_` keys), Diagnostics viewer, in-place API key/provider recovery actions, and release signing configuration in `mobile/android/app/build.gradle.kts`. Keep chat UIs and background polling strictly excluded.

---

## 10. Backend–Mobile Integration

- Validate Mobile Stages 5–7 DTOs against actual backend route responses (`{ data: { items, next_cursor } }`, array `/alerts`, `/dashboard` arrays, `MetricEnvelope` nullable values; documented in `docs/03-api-contract.md` §7.4) rather than legacy Phase 1 placeholders (`docs/07-monitoring.md`).
- Because **Phase 2A** (`0005_accounts.sql`) runs **before** Phase 3 per owner decision, update Stage 4 `Credentials` & Stage 5 `Models` UI/API client contracts to consume `/admin/v1/accounts*` and `account_id`.
- Exercise live mobile app against deployed `relaynest-staging` (HTTPS) covering `401` logout/clear, `429` `Retry-After` banners, stale refresh recovery, and end-to-end provider -> model -> key -> inference visibility.

---

## 11. Security Verification

- Re-verify Android `android:allowBackup="false"`, release `cleartextTrafficPermitted="false"`, debug-only loopback HTTP, and `MethodChannel` `FLAG_SECURE` toggling on reveal & credential secret forms.
- Verify release APK keystore secrets stay strictly outside git and APK artifacts never contain provider keys, `rna_` tokens, or dev credentials.
- Re-verify `ssrf.ts` rules, `corsMiddleware` `403` `OPTIONS`, `safeLog` redaction, non-secret backup allowlist boundary, `RATE_LIMITER` binding in `wrangler.toml`, `security.d1_write_guard_enabled = true`, and `security.provider_host_allowlist` guidance against DNS rebinding.

---

## 12. CI Requirements

- **Backend (`.github/workflows/backend-ci.yml`):** `pnpm install --frozen-lockfile`, `pnpm typecheck` (`0` errors), `pnpm test` (`node:sqlite`, `0` failures), `pnpm test:workers` (`workerd`, `0` failures), `pnpm exec wrangler deploy --dry-run --outdir dist`.
- **Mobile (`.github/workflows/mobile-ci.yml`):** Pinned Flutter `3.50.2` / Dart `3.14.2`, `flutter pub get`, `flutter analyze --fatal-infos` (`0` issues), `flutter test` (`0` failures/skips), `flutter build apk --debug` (and signed `flutter build apk --release` in Phase 4+).
- Maintain deterministic secret scanning across CI logs, review ZIPs, and docs before every push.

---

## 13. Staging Verification

- Deploy backend updates cleanly to isolated `relaynest-staging` + `relaynest-db-staging` (`fa9d6e73-3dd8-401d-84df-969e2a84912e`).
- Re-verify `857a37aa` `.first()` / `.batch()` accounting and any Phase 1B / `0005` migrations on live `relaynest-db-staging` (using non-destructive ID-scoped cleanup rules).
- With temporary owner-supplied staging test keys, verify real non-stream + SSE requests, quota headers, `/remote-models`, and CF GraphQL (`CF_ANALYTICS_TOKEN`) against actual `OpenRouter`, `Groq`, `Gemini`, and `Cerebras` APIs.

---

## 14. Production Deployment Gates *(Separate Owner Approval Required)*

Production deployment is **NOT authorized** by completing audit, staging, or code merges. It requires a dedicated explicit owner go-ahead satisfying all gates:
1. All Backend & Mobile CI gates green on synced `main` commits.
2. Live Staging verification passed with real upstream provider keys, real mobile APK E2E, and enabled D1 Write Budget Guard.
3. Production `backend/wrangler.toml` provisioned cleanly with real `relaynest-db` UUID, `KV` namespace ID, `PUBLIC_BASE_URL`, `[[ratelimits]]`, and rotated production secrets (`OWNER_ADMIN_TOKEN_HASH`, `CREDENTIAL_ENCRYPTION_KEY`, optional `CF_ANALYTICS_TOKEN`).
4. Explicit separate owner written confirmation authorizing `wrangler deploy` and production D1 migrations.

---

## 15. End-to-End Testing

- **Gateway E2E (Staging -> Prod Smoke):** Client request with `rn_` key -> D1 rate limit (`1` slot across fallback retries) -> capability routing -> real OpenRouter/Groq/Gemini/Cerebras inference (non-stream + SSE stream) -> `usage_events` + `usage_daily` + `gateway_requests` + `d1_write_budget_daily` reconciliation.
- **Physical Android Device E2E:** Connect via HTTPS + `rna_` -> Android Keystore reboot persistence -> Provider/Account/Credential setup -> Group/Model/Routing setup -> Key create + hardware `FLAG_SECURE` + 60s clipboard clear -> Verify Dashboard, Usage, Hosting, Alerts, Audit, Settings & Backup Restore.

---

## 16. Final Delivery Requirements

1. Clean, consolidated `main` repository state with accurate, conflict-free `README.md`, `PROGRESS.md`, `VERIFICATION_STATUS.md`, and `docs/audit/` documentation (`docs/00-master-spec.md` untouched).
2. Reproducible verification evidence archive (CI links, staging telemetry report, live provider report, hardware checklist, SHA-256 manifest, secret-free review ZIP).
3. Verified signed Android release APK build (`app-release.apk`) plus non-destructive production smoke report once Phase 5 is explicitly approved by the owner.
