# RelayNest — Master Progress (Single Source of Truth)

- **Audit Snapshot Date:** 2026-12-11 *(Updated after Phase 0 Completion)*
- **Rule Applied:** Zero percentage completion estimates. Implementation state is explicitly separated into **Code exists**, **Tests pass**, **Integration verified**, **Staging verified**, and **Production deployed**.

---

## 1. Latest Project Status

- **Backend (`HAVENORA1/RelayNest`, `main`):** Phase 2 backend (`67a99b8b`) plus the D1 Daily Write Budget Guard (`0004_d1_write_budget.sql`, `.first()` direct read delegation, and `TrackedD1Database.batch()` conservative ambiguous-failure accounting) are merged into `main` at `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca` and passing GitHub Actions CI (`48750851533`).
- **Mobile (`HAVENORA1/Tikala`, `main`):** Flutter Android management application Stages 0–4 + Safety Follow-Up (`3c0123808dd15e8a34b7328fc5ee1b2db7e05930` / docs `8e9979af99308d2d123fa9ed6cb1a96627a9fc31`) pass static analysis, `111` mocked unit/widget tests, and debug APK compilation (`48562247495`). Stages 5–7 are not started. **No `mobile/` folder exists inside `HAVENORA1/RelayNest`.**
- **Account Architecture Redesign (`Provider -> Account -> Credential`):** **`0005_accounts.sql` — DESIGN ONLY, NOT CREATED.** Documented committed `0004_d1_write_budget.sql` reconciliation findings in `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (`§§2.4, 5.5`). Queued in Phase 2A *after* Phase 1B and *before* Flutter Stages 5–7 per owner decision.
- **Production Environment:** **NOT PROVISIONED and NOT DEPLOYED.**

---

## 2. Current Repository Commits

| Repository / Location | Branch | Exact Commit SHA | Date | Notes |
|---|---|---|---|---|
| **`HAVENORA1/RelayNest`** | `main` | `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca` | 2026-12-11 | Merge of `cf410ff3d126eef1bf68d2a03b9170e62485d6d4` (`fix/d1-write-budget-guard`) atop frozen `67a99b8b81f90b216b7928f7f19e963e81f54e03` (`tree` matches `cf410ff3`). Backend + Phase 1–2 docs only. |
| **`HAVENORA1/RelayNest`** | `fix/d1-write-budget-guard` | `cf410ff3d126eef1bf68d2a03b9170e62485d6d4` | 2026-12-11 | Clean merged branch tip (`d370a9b6` cleanup/first + `cf410ff3` batch failure fix; CI Run `48749495249`). |
| **`HAVENORA1/Tikala`** | `main` | `8e9979af99308d2d123fa9ed6cb1a96627a9fc31` | 2026-12-10 | Docs/manifest tip; latest Flutter source code commit is `3c0123808dd15e8a34b7328fc5ee1b2db7e05930` (`4eeccf02...` `mobile/` tree). Dual-repo separation kept. |
| **`HAVENORA1/relaynest-review-docs`** | `main` | `86a4f0dd41147dee5d9992a177e520d34d0db26f` | 2026-12-11 | Public docs-only mirror holding audited `docs/audit/*.md` (zero secrets or runtime code). |
| **Local Workspace** | `master` | `26c1a137` *(uncommitted overlay)* | 2026-12-09 .. 2026-12-11 | Real path: `/data/user/0/ai.antigem/files/home/projects/relaynest` (`/projects/relaynest` shorthand). Tracks `Tikala` `26c1a137`; preserves synced `backend/`, `mobile/`, unpushed `verify-staging-d1-budget.ts`, Phase A design docs (`0005_accounts.sql` design only), Phase 0 aligned root/audit docs, and `PHASE_0_COMPLETION_REPORT.md`. |

---

## 3. Completed Phases

1. **Phase 1 — Architecture, Schema, Contracts, Security & Roadmap Docs (`2026-12-09`):** `docs/00-master-spec.md` (`SHA-256: cd563628...`) through `docs/10-roadmap.md` approved (`RelayNest_Phase_2_Backend_Implementation_Prompt.txt`).
2. **Phase 2 — Core Cloudflare Workers Backend (`67a99b8b`, `2026-12-09..2026-12-10`):** Approved baseline covering `0001..0003` migrations, `/v1/*`, `/admin/v1/*`, encryption, SSRF, routing, rate limits, staging Gate 1 & Gate 2.
3. **D1 Daily Write Budget Guard Stabilization (`857a37aa`, `2026-12-11`):** `0004_d1_write_budget.sql`, atomic reservation/lease/heartbeat/reconcile/recovery, `.first()` delegation, ambiguous vs rollback `batch()` failure accounting, merged into `HAVENORA1/RelayNest` `main`.
4. **Phase 3 Mobile Stages 0–4 (`3c012380` / `8e9979af`, `2026-12-10`):** Scaffold, Keystore connect/auth, Dashboard, API Keys (`rn_`) w/ `FLAG_SECURE` + clipboard cleanup, and Providers/Credentials/Quotas UI verified in CI (mocked APIs).
5. **Phase A Account Architecture Design (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` Rev 6 + Phase 0 Reconciliation, `2026-12-11`):** **DESIGN ONLY (`0005_accounts.sql` NOT CREATED)** — queued as Phase 2A before Flutter Stages 5–7.
6. **Phase 0 Repository Sync Verification, Docs Alignment & Migration Renumbering (`2026-12-11`):** Verified zero runtime code/SQL diffs, confirmed dual-repo model (`HAVENORA1/RelayNest` + `HAVENORA1/Tikala`), created `HAVENORA1/relaynest-review-docs`, superseded pre-Phase-0 draft name `0004_accounts.sql` cleanly in favor of `0005_accounts.sql` (`DESIGN ONLY — NOT CREATED`), reconciled `0004_d1_write_budget.sql` vs Rev 6, updated `docs/03-api-contract.md` §7.4 & root/audit docs, and produced `PHASE_0_COMPLETION_REPORT.md` (no commits/pushes to `RelayNest` or `Tikala` pending owner approval).

---

## 4. Completed Backend Features (`HAVENORA1/RelayNest` `857a37aa`)

- Health check (`/health`, `/v1/health`, `0` D1 writes).
- Static owner authentication (`rna_` SHA-256 constant-time, `0` D1 reads) & gateway `rn_` SHA-256 client authentication (`auth.service.ts`).
- Strict deny-by-default `OPTIONS` CORS blocker (`cors.middleware.ts`) + standardized safe error JSON envelopes & `X-Request-Id` (`error.middleware.ts`).
- Providers CRUD, connection test, remote model discovery, SSRF URL & blocked header validator (`provider.service.ts`, `ssrf.ts`, `public-suffix.ts`).
- Masked Credentials CRUD, AES-256-GCM encryption (`v1`/`v2` decrypt read support, `(providerId, credentialId)` AAD), health reset, per-credential quota snapshot tracking (`encryption.service.ts`, `credential.service.ts`, `quota.service.ts`).
- Fallback Groups CRUD + required capability floor, Models CRUD (`ux_models_group_provider_upstream`) + availability test, KV `models:public:v1` read-through cache & invalidation (`routing.service.ts`, `model.service.ts`, `cache.ts`).
- OpenAI-compatible gateway (`GET /v1/models`, `POST /v1/chat/completions`), adapters (`OpenAICompatible`, `OpenRouter`, `Groq`, `Cerebras`, `Gemini`, `GenericHTTP`), 4 routing strategies, cooldown backoff, provider atomic circuit breaker (`last_failure_at`), non-streaming + SSE streaming & token estimation (`execution.service.ts`, `streaming.ts`, `fallback.service.ts`).
- Atomic D1 fixed-window rate limits (`gw:`, `gw_daily:`, `admin:global`) + zero-D1 pre-auth `InMemoryIpLimiter` / `RATE_LIMITER` binding guard (`rate-limit.service.ts`).
- D1 Daily Write Budget Guard (`0004_d1_write_budget.sql`, `TrackedD1Database`, `write-budget.service.ts`, cron recovery & chunked retention).
- Admin Dashboard aggregator, Usage Summary/Events, Hosting Metrics (`CF GraphQL` wrapper + local D1 stats), Alert thresholds/dedupe/ack/resolve, Audit logging, 27-key Settings, Non-secret Backup Export/Import (`allowAllowlistChange` guard), Diagnostics (`admin/*.routes.ts`).

---

## 5. Completed Flutter Features (`HAVENORA1/Tikala` `8e9979af` / `3c012380`)

- **Stage 0:** Android project (`com.relaynest.app`, `minSdk = 26`), Material 3 light/dark theme, `allowBackup="false"`, release `cleartextTrafficPermitted="false"`, debug loopback HTTP allowlist, Kotlin `MethodChannel("com.relaynest.app/window_security")` (`FLAG_SECURE`).
- **Stage 1:** Keystore `FlutterSecureStorageCredentialStore`, `AppBuildConfig` + `InputValidators` (`rna_` validation, URL normalization rejecting duplicate `/v1` & `/admin/v1`), centralized `RelayNestApiClient` (`GET/POST/PATCH/DELETE`, timeouts, `X-Request-Id`, `Retry-After`, rate-limit headers), `ConnectScreen` (`/health` -> `/admin/v1/session` check before persisting creds, logout clear).
- **Stage 2:** `DashboardScreen` + 6 dashboard widgets showing system/connection status, gateway base URL, provider/credential/key summaries, usage_today, recent 10 requests, pull-to-refresh, stale-cache fallback on error, and `401` logout clearing.
- **Stage 3:** `ApiKeysScreen` + `KeysController` (`create`, `rotate`, `revoke`, `delete`, duplicate-submit locks, uncertain network recovery, `OneTimeKeyRevealDialog` enforcing `FLAG_SECURE`, race-safe SHA-256 digest clipboard clearing across dispose/logout/detached states).
- **Stage 4:** `ProvidersScreen`, `ProviderDetailsScreen`, `ProviderFormScreen`, `CredentialsScreen`, `CredentialDetailsScreen`, `CredentialFormScreen`, `ConnectionTestResultDialog` + `ProvidersController` (`ProviderValidators` SSRF/header parity, `generic_http` `/test` safety guard, credential `/test` confirmation modal, unknown enum preservation, `FLAG_SECURE` secret entry, per-credential quotas).

---

## 6. Database and Migration Status

- **Existing Migrations (`4` files, `18` tables):**
  - `0001_init.sql` (`16` core tables + `16` indexes)
  - `0002_seed_defaults.sql` (`default` policy + `29` default settings; `security.d1_write_guard_enabled = 'false'`)
  - `0003_circuit_window.sql` (`providers.last_failure_at`)
  - `0004_d1_write_budget.sql` (`d1_write_budget_daily` + `d1_write_reservations` + `idx_d1_write_reservations_recover`)
- **Verification:** `0001`–`0004` pass in `node:sqlite` and CI `workerd` (`48750851533`). Applied to Staging D1 (`relaynest-db-staging` `fa9d6e73...`) in Run `48744659575` (`3e516f7a`). Production D1 is unprovisioned (`0000...`).
- **Pending Future Migration (`0005`):** **`0005_accounts.sql` — DESIGN ONLY, NOT CREATED** *(superseded pre-Phase-0 draft name `0004_accounts.sql` replaced everywhere in Phase 0)*.

---

## 7. Security Implementation Status

- **Implemented & Unit/CI Tested:** `rna_`/`rn_` key hashing + constant-time verify, AES-256-GCM credential encryption (`(providerId, credentialId)` AAD), SSRF URL & header validation, strict `403` `OPTIONS` CORS denial, log/error secret redaction, Android `allowBackup="false"`, Keystore storage abstraction, `FLAG_SECURE` Dart/Kotlin bridge, SHA-256 digest clipboard auto-wipe & async dispose guard.
- **Implemented with Caveats / Gaps:** Worker `fetch()` cannot prevent DNS rebinding without populating `security.provider_host_allowlist`; production `[[ratelimits]]` binding commented out in `wrangler.toml`; bulk credential `v1 -> v2` re-encryption & encrypted backup (`rnbackup1`) unimplemented; Android hardware Keystore/`FLAG_SECURE`/signing **NOT VERIFIED — evidence unavailable.**

---

## 8. CI Verification Status

| Repo | Workflow | Latest Run ID & Ref | Conclusion | Observed Output |
|---|---|---|---|---|
| `HAVENORA1/RelayNest` | `.github/workflows/backend-ci.yml` | `48750851533` (`main` `857a37aa`) | **PASS (`success`)** | `pnpm typecheck` (`0` errors), `pnpm test` (`9` files, `48/48` tests), `pnpm test:workers` (`1` file, `4/4` tests), `wrangler deploy --dry-run` (`576.90 KiB` / gzip `109.08 KiB`). |
| `HAVENORA1/RelayNest` *(local)* | Local Android Termux | Workspace `backend/` (`2026-12-11`) | **PASS** | `pnpm typecheck` (`0` errors), `pnpm test` (`9/9` files, `48/48` tests in `10.41s`). `workerd` unsupported on ARM64 Android. |
| `HAVENORA1/Tikala` | `.github/workflows/mobile-ci.yml` | `48562247495` (`3c012380`, matches `HEAD` `8e9979af`) | **PASS (`success`)** | Flutter `3.50.2` / Dart `3.14.2`, `flutter analyze --fatal-infos` (`0` issues in `9.3s`), `flutter test` (`18` files, `111/111` tests), `flutter build apk --debug` (`app-debug.apk` built, artifact `16414630247`). |

---

## 9. Staging Verification Status

- **Phase 2 Baseline Staging (`48476748448`, `2026-12-10`):** Passed `0001`–`0003` D1 migrations, `UPDATE RETURNING`, FK enforcement, `db.batch()` rollback, KV CRUD/invalidation, and Edge `RATE_LIMITER` (`429` + 10s recovery) on `relaynest-staging` + `relaynest-db-staging` (`fa9d6e73...`).
- **D1 Write Budget Guard Staging (`48744659575` on `fix/d1-write-budget-guard` `3e516f7a`, `2026-12-11`):** Applied `0004_d1_write_budget.sql` to `relaynest-db-staging`; verified real Edge Worker `42 == 42` observed/estimated D1 writes, `503` hard-stop (`0` writes), concurrent reservation bursts, and mocked-upstream SSE heartbeats.
- **Current Staging Delta After `857a37aa`:** Final cleanup & `tracked-d1.ts` `.first()` / `.batch()` failure accounting commits (`d370a9b6`, `cf410ff3`, `857a37aa`) did NOT rerun live staging — live edge state of `relaynest-staging` at `857a37aa` is **`NOT VERIFIED — evidence unavailable.`** Live third-party AI provider calls (`OpenRouter`, `Groq`, `Gemini`, `Cerebras`) & live CF GraphQL Analytics in staging are **`NOT VERIFIED — evidence unavailable.`**

---

## 10. Production Deployment Status

- **Status:** **NOT DEPLOYED.**
- `backend/wrangler.toml:12-27` still holds placeholder UUIDs (`00000000-0000-0000-0000-000000000000`) for production `DB` and `KV`, commented `PUBLIC_BASE_URL` / `CF_ACCOUNT_ID` / `[[ratelimits]]`, and unprovisioned secrets (`OWNER_ADMIN_TOKEN_HASH`, `CREDENTIAL_ENCRYPTION_KEY`, optional `CF_ANALYTICS_TOKEN`). Zero production migrations or worker deploys have occurred.

---

## 11. Partially Completed Features

1. **Usage Tracking & Request History:** `?since=` filter ignored in `usage.repository.ts:305-352` for `provider`/`credential`/`day`; strict `created_at < ?` cursors in `usage_events` & `audit_events` can skip same-ms ties; `gateway_requests` history capped at dashboard's latest 10 items (missing `provider` & `tokens_total`).
2. **Provider/Credential Diagnostics & Lifecycle:** `GenericHttpAdapter.testConnection` fails unconditionally and degrades health; soft errors (`503`/timeout) mark credentials `invalid`; `ProviderDto` omits `last_failure_at`.
3. **Hosting Metrics:** `HostingMetricsService.getHostingReport()` omits `worker_subrequests_daily` even though `refreshFromCloudflareAnalytics()` persists it.
4. **API Key & Credential Maintenance Endpoints:** Missing `PATCH /admin/v1/keys/:id`, `POST /admin/v1/providers/:id/reset-health`, encrypted `rnbackup1` backup export/import, and `/admin/v1/credentials/reencrypt` (`v1 -> v2`).
5. **D1 Guard Provisioning Default:** `0002_seed_defaults.sql:64` defaults `security.d1_write_guard_enabled` to `'false'` until explicitly enabled.

---

## 12. Features Not Started (`NOT IMPLEMENTED`)

1. **Flutter Stage 5:** Fallback Groups, Models, Capabilities, and Routing Policy screens/controllers.
2. **Flutter Stage 6:** Dedicated Usage Summary/Events, Hosting Monitor, Alerts & Thresholds, and Audit Log screens/controllers.
3. **Flutter Stage 7 & Release Build:** Settings editor, Backup Export/Import UI, Diagnostics UI, and Android release keystore signing (`build.gradle.kts:28-31`).
4. **Account Architecture Runtime (`Provider -> Account -> Credential`):** Migration (`0005_accounts.sql`), `/admin/v1/accounts*`, account-level circuit breaker + half-open probe leases, account-first round-robin, and `model_account_eligibility` (currently local `DESIGN ONLY`).
5. **Production Infrastructure:** Production Cloudflare D1/KV/secrets provisioning, live third-party provider verification, and live Mobile <-> Backend E2E verification.

---

## 13. Known Bugs

1. **Migration Filename Collision (`RESOLVED IN DESIGN` — Phase 0):** Superseded draft name `0004_accounts.sql` replaced across all Phase A & Phase 3 docs with **`0005_accounts.sql` (`DESIGN ONLY — NOT CREATED`)**; documented Rev 6 vs committed `0004_d1_write_budget.sql` (`d1-write-accounting.ts`) reconciliation in `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (`§§2.4, 5.5`). *(Unresolved runtime D1 accounting items remain flagged for Phase 2A before enabling `accountsSchemaActive`.)*
2. **Silent `?since=` Ignored (`P1`):** `backend/src/repositories/usage.repository.ts:309-352` ignores `?since=` for `day`, `provider`, and `credential` summaries.
3. **Destructive `/test` on `generic_http` & Transient Errors (`P2`):** `provider.service.ts:342-365` & `credential.service.ts:242-264` mark `generic_http` providers `degraded` / credentials `invalid` on `/test` (only guarded client-side in Flutter Stage 4 UI).
4. **Pagination Tie Skip Risk (`P2`):** Strict `created_at < ?` in `usage.repository.ts:290` & `audit.repository.ts:38`.

---

## 14. Known Limitations

- Worker `fetch()` cannot inspect resolved IP addresses post-DNS (`ssrf.ts:79-83`); DNS rebinding defense relies on `security.provider_host_allowlist`.
- Cloudflare Free Plan `100,000 rows_written/day` limit applies account-wide across all D1 databases under one Cloudflare account.
- Edge `InMemoryIpLimiter` resets on isolate eviction and cannot aggregate across PoPs; global edge rate limiting requires binding `[[ratelimits]]`.
- Backend `usage_events` & `audit_events` cursor routes omit server-side filter query params; `/usage/summary` omits provider/credential display names.
- Single owner `rna_` token model has no in-app session revocation (requires `wrangler secret put` rotation if device lost).

---

## 15. Current Blockers

1. Local uncommitted workspace overlay (`/data/user/0/ai.antigem/files/home/projects/relaynest` has Phase 0 aligned docs + local-only `backend/scripts/verify-staging-d1-budget.ts` + `PHASE_0_COMPLETION_REPORT.md` awaiting owner commit confirmation for dual repos `HAVENORA1/RelayNest` & `HAVENORA1/Tikala`).
2. Phase 1B backend fixes needed prior to Phase 2A / Stage 5–6 dependencies (`?since=` filter, `generic_http` `/test` guard, cursor ties).
3. Unresolved D1 write-accounting reconciliation items between `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` Rev 6 and `d1-write-accounting.ts` (`166`/`188` vs `161`, `winAttemptMax` `36` vs `38`, `model_account_eligibility` index spec, unbatched settings reads) deferred to Phase 2A.
4. No live upstream AI keys (`OpenRouter`/`Groq`/`Gemini`/`Cerebras`) or release keystore provisioned.

---

## 16. Last Successfully Verified Milestone

- **Backend:** Merge commit `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca` on `HAVENORA1/RelayNest` `main` — GitHub Actions Run `48750851533` (`2026-12-11`): `pnpm typecheck` PASS, `48/48` Node tests PASS, `4/4` `workerd` tests PASS, `wrangler deploy --dry-run` PASS.
- **Mobile:** Code commit `3c0123808dd15e8a34b7328fc5ee1b2db7e05930` / docs `8e9979af99308d2d123fa9ed6cb1a96627a9fc31` on `HAVENORA1/Tikala` `main` — GitHub Actions Run `48562247495` (`2026-12-10`): Flutter `3.50.2`, `0` analyzer issues, `111/111` tests PASS, `app-debug.apk` built.

---

## 17. Next Authorized Development Step

- **Completed Now:** **Phase 0** (repository sync verification, local workspace classification, `0005_accounts.sql` renumber, D1 budget & API contract reconciliation, root/audit docs alignment, `PHASE_0_COMPLETION_REPORT.md` — stopping cleanly without committing/pushing).
- **Recommended Next Execution Step (pending owner approval):** Review Phase 0 diff & authorize **Phase 1B — Targeted Backend Correctness Fixes** (`Phase 0 -> Phase 1B -> Phase 2A -> Phase 3 -> Phase 4 -> Phase 5`).

---

## 18. Phase 0 Locked Decisions & Remaining Open Authorizations

**Locked by Owner (`2026-12-11`):**
1. **Dual-Repo Architecture Kept:** Maintain separate `HAVENORA1/RelayNest` (backend) and `HAVENORA1/Tikala` (mobile), plus `HAVENORA1/relaynest-review-docs` (public docs-only audit mirror); **do NOT create a monorepo**.
2. **Local Workspace Kept:** Preserve `/data/user/0/ai.antigem/files/home/projects/relaynest` local files without deletion.
3. **Locked Execution Order:** `Phase 0 -> Phase 1B (Backend fixes) -> Phase 2A (Account Architecture 0005_accounts.sql) -> Phase 3 (Flutter Stages 5–7) -> Phase 4 (Staging + Real Providers + Release Signing + Physical Device E2E) -> Phase 5 (Production)`.

**Remaining Pending Owner Authorizations:**
1. Confirm Phase 0 diff for committing/pushing aligned docs to `HAVENORA1/RelayNest`, `HAVENORA1/Tikala`, and `HAVENORA1/relaynest-review-docs`.
2. Explicitly approve **Phase 1B** (`?since=`, `generic_http` test guard, composite cursor, additive `/requests`, `PATCH /keys/:id`, `POST /providers/:id/reset-health`, `last_failure_at`, `worker_subrequests_daily`).
3. Explicitly approve **Phase 2A** (`0005_accounts.sql`, `d1-write-accounting.ts` reconciliation) when Phase 1B completes, and later **Phase 4 / Phase 5** staging/production credentials & deploy gates.

---

## 19. Detailed Master Progress Matrix *(No Percentages)*

| Feature / Milestone | Code Exists | Tests Pass | Integration Verified *(Real Upstream / Device)* | Staging Verified | Production Deployed | Latest Verified Evidence / Commit |
|---|---|---|---|---|---|---|
| Phase 1 Docs (`docs/00..10`) | Yes | N/A | N/A | N/A | N/A | `cd563628...` (`2026-12-09`, both repos) |
| Worker Entry, Health, `rna_`/`rn_` Auth | Yes (`RelayNest`) | Yes (`48/48`, `4/4`) | `NOT VERIFIED` *(Mobile->Worker live E2E not run)* | Yes (`48476748448` / `48744659575` on `3e516f7a`) | **No** | `857a37aa` (CI `48750851533`) |
| Providers, Creds (AES-GCM), Quotas, Groups, Models | Yes (`RelayNest`) | Yes (Node mocked) | **No** *(real provider keys not run)* | DB schema & CRUD (`48476748448`) | **No** | `857a37aa` (CI `48750851533`) |
| Adapters, Gateway `/v1/*`, Routing, SSE Streaming | Yes (`RelayNest`) | Yes (mocked `fetch`) | **No** *(real OpenRouter/Groq/Gemini/Cerebras not run)* | Partial (`48744659575` `.invalid` fallback & mocked-SSE) | **No** | `857a37aa` (CI `48750851533`) |
| Rate Limiting & Pre-Auth IP Guard | Yes (`RelayNest`) | Yes (`Node` + `workerd`) | N/A | Yes (`48476748448` `RATE_LIMITER` `429`/recover) | **No** | `857a37aa` (CI `48750851533`) |
| D1 Write Budget Guard (`0004_d1_write_budget.sql`) | Yes (`RelayNest`) | Yes (`12` Node + `workerd`) | `NOT VERIFIED` *(real Edge SIGKILL not run)* | Partial (`3e516f7a` `48744659575`; `857a37aa` delta `NOT VERIFIED`) | **No** | `857a37aa` (CI `48750851533`) |
| Usage, Hosting Metrics, Alerts, Audit, Settings, Backup | Yes (`RelayNest`) | Yes (Node; `?since=` bug open) | **No** *(live CF GraphQL unverified)* | DB tables exist (`48476748448`) | **No** | `857a37aa` (CI `48750851533`) |
| Account Architecture (`Provider->Account->Credential`, `0005_accounts.sql`) | **No** (`DESIGN ONLY` — `0005_accounts.sql` NOT CREATED) | SQLite prototype only (`9` cases local) | **No** | **No** | **No** | `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` Rev 6 + Phase 0 Reconciliation |
| Mobile Stages 0–1 (Shell, Keystore, Connect) | Yes (`Tikala`) | Yes (`27`->`111` total) | **No** *(physical Keystore & live Worker E2E unverified)* | **No** | **No** | `3c012380` / `8e9979af` (CI `48562247495`) |
| Mobile Stage 2 (Dashboard, Stale State) | Yes (`Tikala`) | Yes (mocked HTTP) | **No** | **No** | **No** | `3c012380` / `8e9979af` (CI `48562247495`) |
| Mobile Stage 3 (API Keys `rn_`, `FLAG_SECURE`, Clipboard) | Yes (`Tikala`) | Yes (widget/unit mocks) | **No** *(device `FLAG_SECURE`/clipboard unverified)* | **No** | **No** | `3c012380` / `8e9979af` (CI `48562247495`) |
| Mobile Stage 4 (Providers, Creds, Quotas + Safety Fix) | Yes (`Tikala`) | Yes (widget/unit mocks) | **No** | **No** | **No** | `3c012380` / `8e9979af` (CI `48562247495`) |
| Mobile Stage 5 (Groups, Models, Routing UI) | **No** | **No** | **No** | **No** | **No** | Not started |
| Mobile Stage 6 (Usage, Hosting, Alerts, Audit UI) | **No** | **No** | **No** | **No** | **No** | Not started |
| Mobile Stage 7 (Settings, Backup/Restore, Diagnostics, Release APK) | **No** *(debug APK only)* | **No** | **No** | **No** | **No** | `build.gradle.kts:27-31` unsigned |
