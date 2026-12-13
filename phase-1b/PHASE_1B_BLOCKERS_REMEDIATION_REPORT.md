# RelayNest — Phase 1B Safety Review Blockers Remediation Report

**Part 1 Documentation Publication (`HAVENORA1/relaynest-review-docs` `main`):** `b910be1fbfe5325ee1265af3e395bbd91da27665`  
**Part 2 Remediation Branch (`HAVENORA1/RelayNest`, local isolated branch):** `fix/phase-1b-safety-review-blockers`  
**Remediation Commit SHA:** `79c8c864cf8ba89c044804da56cbf730b5dd87c1`  
**Base Commit (`fix/phase-1b-jobs-b-g-remediation` — untouched):** `affaa5a59f06784a0899447b07902f3baf7523dd`  
**Verification Branch (`verify/phase-1b-staging-harness` — untouched):** `d0148e0ec8d651377a71850cb9976ef0a268520c`  
**Authoritative `main` (`RelayNest` — untouched):** `cb7f8b8370bd6db4b2476309314f5c4c9bfedca2`  
**Frozen Backend Runtime (`05890f7f34627d567445b689896aa5eb5e1e4243`):** **UNTOUCHED** (`git diff 05890f7f -- backend/src backend/migrations backend/wrangler.toml docs/00-master-spec.md` is empty)  
**PR #1 (`https://github.com/HAVENORA1/RelayNest/pull/1`):** Remains `OPEN` / `isDraft: true`, **UNMERGED**  
**Cloudflare Staging / D1 / KV / Secrets / Deployments:** **ZERO MUTATIONS** (not deployed, not dispatched, no secrets altered)  
**Date:** `2026-12-13` (`+05:30`)

---

## 1. Root Causes Verified & Fixes Implemented (`fix/phase-1b-safety-review-blockers` @ `79c8c864`)

### 1. `rate_limit_windows` Leakage in `Job B`
- **Verified Root Cause:** `Job B` Step 4 polled `GET ${STAGING_URL}/admin/v1/session` up to 5 times in inline bash ([phase1b-staging-verify.yml](file:///data/user/0/ai.antigem/files/home/projects/relaynest-backend/.github/workflows/phase1b-staging-verify.yml)). Every authenticated hit executes `createPostAuthAdminRateLimitMiddleware()` (`backend/src/index.ts:64`, `rate-limit.service.ts:300`), inserting/updating `(scope='admin:global', window_start)` in D1 `rate_limit_windows`. With staging `[env.staging.triggers] crons = []` (`backend/wrangler.toml:34`), `Job B` never cleaned that row and `Job C` snapshotted *after* `Job B`, causing `Job F` (`PARITY_FAILED (counts[rate_limit_windows])`) to fail deterministically against `Job A`'s empty baseline.
- **Fix Implemented:**
  - Extracted shared DRY helpers `snapshotAdminRateLimitWindows()` and `restoreAdminRateLimitWindows()` in [common.ts](file:///data/user/0/ai.antigem/files/home/projects/relaynest-backend/backend/scripts/phase1b-staging/common.ts) (reused by both `CleanupTracker` and `Job B`).
  - Added `runJobBPostDeploySmokeCheck()` (`common.ts`) wired to `STAGING_HARNESS_JOB=job-b-smoke` ([cli.ts](file:///data/user/0/ai.antigem/files/home/projects/relaynest-backend/backend/scripts/phase1b-staging/cli.ts)): polls public `GET /health` (**0 D1 writes**) for Worker deployment readiness, snapshots `admin:global` windows, runs authenticated `GET /admin/v1/session` validating `authenticated === true` and `environment === 'staging'`, and restores/deletes ONLY `Job B`'s `admin:global` window in `finally`.
  - Replaced raw `/admin/v1/session` `curl` loop in `Job B` Step 4 with `STAGING_HARNESS_JOB=job-b-smoke` and added static policy enforcement `auditJobBAdminTokenAndRateLimitSafety()` (`safety.ts`).

### 2. `OWNER_ADMIN_TOKEN_HASH` Validation Ordering in `Jobs B` & `F`
- **Verified Root Cause:** `Job B` mutated `OWNER_ADMIN_TOKEN_HASH` to `EPHEM_HASH` *before* checking `D1_META`, `LIVE_CREDENTIALS_COUNT`, `CREDENTIAL_ENCRYPTION_KEY` presence, and `key-gate`, while `Job F` (`needs.job_b_deploy_staging.result != 'skipped'`) scrambled `OWNER_ADMIN_TOKEN_HASH` unconditionally even when `Job B` aborted before ever touching secrets (e.g., `kv-preflight`, pre-checkout, or default `halt_if_existing_key`).
- **Fix Implemented (Preserving Full Anti-TOCTOU Protection):**
  - **Two-phase `Job B` check:** Step 1 runs read-only D1 identity (`D1_META`), `PRELOCK_CREDENTIALS_COUNT`, secret presence (`PRELOCK_ENC_PRESENT`), and `key-gate` **before** touching `OWNER_ADMIN_TOKEN_HASH` so deterministic preflight/policy/race failures abort without breaking any owner admin token. Step 2 locks `OWNER_ADMIN_TOKEN_HASH` (`ADMIN_HASH_TOUCHED=true` + `EPHEM_HASH`) **and immediately re-queries** `LIVE_CREDENTIALS_COUNT` (`LIVE_CREDS_JSON`) + asserts `LIVE_CREDENTIALS_COUNT == PRELOCK_CREDENTIALS_COUNT` + re-runs post-lock `key-gate` (closing any TOCTOU window).
  - **Fail-closed `admin_hash_touched` propagation (`Job B` → `Job F`):** `Job B` exports `admin_hash_touched` via an `if: always()` `admin_lock_status` step (`working-directory: ${{ github.workspace }}`). `Job F` executes read-only D1 & KV parity checks first, then executes an `if: always()` fail-closed lockdown step evaluated via `shouldJobFScrambleAdminToken()` semantics (`safety.ts`): scrambles `OWNER_ADMIN_TOKEN_HASH` in all exposed/uncertain cases (`admin_hash_touched=true`, `''`, `B=success`, or any `C/D/E != skipped`), and skips scrambling ONLY when `UPSTREAM_JOB_B_ADMIN_HASH_TOUCHED === 'false'`, `B !== 'success'`, and `C/D/E === 'skipped'`.
  - Added static guards `auditJobBAdminTokenAndRateLimitSafety()` and `auditJobFAdminTokenOrdering()` (`safety.ts`).

### 3. `Job D` `snapshotTodayBudget()` & Background Settlement Alignment
- **Verified Root Cause:** `runJobDProviderTests()` ([job-d-provider.ts](file:///data/user/0/ai.antigem/files/home/projects/relaynest-backend/backend/scripts/phase1b-staging/job-d-provider.ts)) sends `/v1/chat/completions` requests (fallback + SSE + optional disposable), which mutate `d1_write_budget_daily` and `d1_write_reservations` whenever `security.d1_write_guard_enabled == true`, yet omitted `tracker.snapshotTodayBudget(todayUtc)`, omitted fallback `x-request-id` tracking before `flushJournal()`, and hardcoded `expectReservationReconciled: false`.
- **Fix Implemented:**
  - `job-d-provider.ts` now derives `todayUtc` via `(options.now ?? Date.now)()`, calls `await tracker.snapshotTodayBudget(todayUtc)` prior to initial `flushJournal()`, records fallback `x-request-id` headers into `tracker.requestIds` + journal, and passes `expectReservationReconciled: preEnabledWriteGuard` (`origSettings['security.d1_write_guard_enabled'] === true` or `'true'`) to `waitForBackgroundWritesSettled()`.

### 4. `PacedAdminClient` `POST` Timeout Retry Behavior
- **Verified Root Cause:** `PacedAdminClient.admin()` (`common.ts`) retried ALL HTTP methods (including non-idempotent `POST`) up to `maxRetries` on thrown `catch (err)` transport/timeout exceptions (`AbortSignal.timeout`, `TimeoutError`, socket reset), risking duplicate creation or `409 Conflict` masking an uncommitted/untracked resource committed on Attempt 1.
- **Fix Implemented:**
  - Normalized method (`upperMethod = method.trim().toUpperCase()`), explicitly allowlisted `IDEMPOTENT_TRANSPORT_RETRY_METHODS = new Set(['GET', 'HEAD', 'OPTIONS', 'PUT', 'PATCH', 'DELETE'])`, and aborted immediately on Attempt 1 (`no retry`) with a redacted `ADMIN_REQUEST_FAILED` error when a non-idempotent method (including `POST`) throws a transport/timeout error.
  - Preserved HTTP `429` `Retry-After`/backoff retries for `POST` (because rate-limit middleware rejects before route handlers mutate D1) and preserved transient transport/timeout retries for idempotent methods (`GET`, `PATCH`, `DELETE`, `PUT`, `HEAD`, `OPTIONS`).

### 5. `PR #1` and `main` Branch Synchronization Guard & Status
- **Verified Root Cause & Constraint:** Live merging of PR #1 and pushing `.github/workflows/phase1b-staging-verify.yml` to `main` are strictly prohibited during this isolated fix task. In addition, the workflow lacked an explicit guard verifying that the executing `main` commit's `.github/workflows/phase1b-staging-verify.yml` blob matches the checked-out `approved_harness_sha` workflow blob.
- **Fix Implemented (Code/Workflow Side):**
  - Added fail-closed workflow blob parity check (`WORKFLOW_MAIN_HARNESS_DESYNC`) in `Job A` `harness_verify` (`phase1b-staging-verify.yml`), pure helper `verifyMainHarnessWorkflowSync()`, and static workflow check `auditJobAMainHarnessWorkflowSync()` (`safety.ts`): whenever `approved_harness_sha` is supplied, `Job A` fetches `${GITHUB_SHA}` and aborts unless `git rev-parse "${GITHUB_SHA}:.github/workflows/phase1b-staging-verify.yml"` matches `${HARNESS_SHA}:.github/workflows/phase1b-staging-verify.yml`.

---

## 2. Files Changed on `fix/phase-1b-safety-review-blockers` (`affaa5a5..79c8c864`)

| File | Diff Summary | Lines | SHA-256 (`79c8c864`) |
|---|---|---|---|
| `.github/workflows/phase1b-staging-verify.yml` | +main<->harness blob sync (`Job A`), pre-lock `key-gate` + `job-b-smoke` + `admin_hash_touched` (`Job B`), read-only-first + gated `always()` scramble (`Job F`) | `2286` | `c9952ad1ac31a57eb2df255f0168dfabd76576ce52391bbe0d19c9efc9968567` |
| `backend/scripts/phase1b-staging/cli.ts` | Wire `STAGING_HARNESS_JOB=job-b-smoke` to `runJobBPostDeploySmokeCheck` | `223` | `0916a43e637aa5777781e803b56ea3c294742df49f8fc3c03ef3d5d669d2d4d1` |
| `backend/scripts/phase1b-staging/common.ts` | Shared `admin:global` RL helpers, `runJobBPostDeploySmokeCheck`, disable `POST` transport/timeout retries | `2581` | `59cd6d060969f0f9b4fc32baea3caced34f5d85a80f0633a6442d67dd37dd87d` |
| `backend/scripts/phase1b-staging/job-d-provider.ts` | `snapshotTodayBudget(todayUtc)`, fallback `x-request-id` journal tracking, `expectReservationReconciled: preEnabledWriteGuard` | `453` | `48cb92c64a4cd85a94709427b7a60936c7567bd7dae6b2dd48c749dd1d28272` |
| `backend/scripts/phase1b-staging/safety.ts` | `shouldJobFScrambleAdminToken`, `verifyMainHarnessWorkflowSync`, `auditJobAMainHarnessWorkflowSync`, `auditJobBAdminTokenAndRateLimitSafety`, `auditJobFAdminTokenOrdering` | `1507` | `7723c26d17c70fd79e4e232c43ed0c39c707be9299529951a77afa23006542ec` |
| `backend/tests/phase1b-staging-harness.test.ts` | New regression suite for Blockers 1–5 (`+4 new tests` + updated non-idempotent `POST` retry check) | `3953` | `d03e9f52d4b9820beb8d47862d45d89cfa352dea0997585bf0d89db136dd4e7c` |

*Total delta vs `affaa5a5`: `6 files changed, 1000 insertions(+), 96 deletions(-)`. All changed paths remain strictly inside the `verifyHarnessCheckoutScope()` allowlist.*

---

## 3. Before / After Verification Results

| Check | Before (`affaa5a5`, local Termux Android ARM64) | After (`79c8c864`, local Termux Android ARM64) |
|---|---|---|
| `pnpm typecheck` (`tsconfig.json` + `tsconfig.test.json`) | **PASS** | **PASS** |
| Standalone strict harness `tsc --noEmit` (`--strict --noUncheckedIndexedAccess`) | **PASS** | **PASS** |
| `pnpm test` (`vitest run`) | **11/11 files, 91/91 tests PASS** (`phase1b-staging-harness.test.ts`: 38 tests) | **11/11 files, 95/95 tests PASS** (`phase1b-staging-harness.test.ts`: 42 tests) |
| Workflow formatting & bash syntax (`bash -n` on all 30 `run:` blocks, zero tabs/CRLF) | Not re-run locally on `affaa5a5` | **PASS** (`YAML_INDENT_AND_BASH_SYNTAX_OK blocks=30 lines=2286`) |
| `git diff --check` | Clean | **PASS** (`0` whitespace errors) |
| Frozen baseline diff vs `05890f7f` (`src`, `migrations`, `wrangler.toml`, `docs/00-master-spec.md`) | Empty | **EMPTY (`FROZEN_PATHS_CHECK_OK`)** |
| `pnpm test:workers` (`vitest.workers.config.ts`) & `wrangler deploy --dry-run` | **UNSUPPORTED LOCALLY** (`Error: Unsupported platform: android arm64 LE` in `workerd`; `4/4` PASS & dry-run PASS observed on Linux x86_64 CI Run `49054435790` for `affaa5a5`) | **NOT RUN LOCALLY** (`workerd` unsupported on Android ARM64; requires Linux CI after push approval) |

---

## 4. Remaining Blockers & PR #1 Readiness

- **Is PR #1 ready for merge as-is?** **NO.** PR #1 (`https://github.com/HAVENORA1/RelayNest/pull/1`) still points to `affaa5a59f06784a0899447b07902f3baf7523dd` and lacks `79c8c864cf8ba89c044804da56cbf730b5dd87c1`.
- **Is `fix/phase-1b-safety-review-blockers` (`79c8c864`) ready for separate code/CI review?** **YES** for remote push/Linux CI review (pending owner authorization to push `fix/phase-1b-safety-review-blockers` and open/update PR toward `verify/phase-1b-staging-harness` so Linux Workerd CI runs).
- **Remaining Blockers Before Live Staging Execution (`Jobs B–G`):**
  1. Push `79c8c864` (after owner approval), pass Linux x86_64 `RelayNest Backend CI` (`typecheck`, Node tests, `workerd`, `wrangler deploy --dry-run`), merge PR #1 / `79c8c864` into `verify/phase-1b-staging-harness`, and sync `.github/workflows/phase1b-staging-verify.yml` onto `main`.
  2. Run fresh read-only `Gate 1` / `Job A` (`mode=read_only_preflight`) to verify live D1 counts, KV `models:public:v1` state/TTL, and whether `relaynest-staging` still runs `ffcfe7d8` (pre-`05890f7f`).
  3. Confirm GitHub `staging` Environment write secrets (`CLOUDFLARE_STAGING_WRITE_API_TOKEN`, etc.) and provision owner HTTPS port-443 `mock_provider_base_url`.
