# RelayNest — Phase 1B Future Execution Approval Gates (DO NOT EXECUTE)

**Prerequisites Before Gate 1 May Even Begin (`C. BLOCKED` Resolution):**
Because `affaa5a5` currently sits on Draft PR `#1` (`fix/phase-1b-jobs-b-g-remediation` -> `verify/phase-1b-staging-harness`), and `main` (`cb7f8b83`) holds the pre-remediation `.github/workflows/phase1b-staging-verify.yml`, the owner must first review and authorize:
1. Merging/resolving Draft PR `#1` into `verify/phase-1b-staging-harness` (recommended: first land minimal fixes for the 4 HIGH workflow/harness safety findings identified in [PHASE_1B_STAGING_EXECUTION_SAFETY_REVIEW.md](file:///sdcard/Download/PHASE_1B_STAGING_EXECUTION_SAFETY_REVIEW.md): (a) move `Job B` `LIVE_CREDENTIALS_COUNT` + `key-gate` read check *before* `OWNER_ADMIN_TOKEN_HASH` rotation & gate `Job F` scramble on `ADMIN_HASH_TOUCHED`; (b) clean or account for `Job B` `/admin/v1/session` `admin:global` `rate_limit_windows` row OR decouple deploy from test run; (c) disable `POST` transport timeout retries in `PacedAdminClient`; (d) add `snapshotTodayBudget` guard to `Job D`).
2. Syncing ONLY `.github/workflows/phase1b-staging-verify.yml` onto `main` so `workflow_dispatch` uses the remediated workflow.
3. Confirming `environment: staging` has required reviewer `HAVENORA1` and configuring `mock_provider_base_url` (HTTPS port-443 mock origin) before Gate 4.

> **Anti-Bundling Rule:** Deployment (`Gate 2`), secret handling (`Gate 3`), data-mutating tests (`Gate 4`), recovery (`Gate 5`), and final lockdown (`Gate 6`) **MUST NOT** be bundled into one blanket authorization. Each gate requires explicit owner sign-off based on evidence from the preceding gate.

---

## Necessity Analysis: Worker Deployment & Secret Operations

1. **Is Worker Deployment Necessary?**
   - **Evidence:** Historical Run `48826143591` recorded `relaynest-staging` deployment `ffcfe7d8-06a2-45e4-abc3-db6b85a6f97c` created at `2026-12-11T08:25:44.367Z` (`13:55:44+05:30`), which is **2h 16m earlier** than commit `05890f7f34627d567445b689896aa5eb5e1e4243` (`2026-12-11T16:11:50+05:30`). That older deployment corresponds to temporary `fix/d1-write-budget-guard` staging tests (`3e516f7a`) and **precedes** Phase 1B Backend Correctness (`GET /admin/v1/requests`, `PATCH /admin/v1/keys/:id`, `POST /providers/:id/reset-health`, `generic_http` non-mutating `/test`, composite `(created_at, id)` cursors).
   - **Conclusion:** If Gate 1 confirms the latest staging deployment timestamp is still prior to `05890f7f` (`2026-12-11T16:11:50+05:30`), **a one-time isolated Gate 2 deployment of `05890f7f` IS required** before testing `05890f7f`. If Gate 1 proves `05890f7f` is already deployed, **SKIP Gate 2 entirely** (`0` Worker changes!). Repeatedly re-deploying on every test run is unnecessary.
2. **Are `CREDENTIAL_ENCRYPTION_KEY` Operations Necessary?**
   - **Conclusion:** **NO.** Historical Run `48826143591` confirmed `CREDENTIAL_ENCRYPTION_KEY` already exists on `relaynest-staging` (`encryption_key_present = true`, `credentials = 0`). Gate 3 enforces **`preserve_existing_key` (`KEEP_EXISTING_KEY`)** — strictly zero modification, overwrite, or rotation of `CREDENTIAL_ENCRYPTION_KEY`. Only if Gate 1 discovers `CREDENTIAL_ENCRYPTION_KEY` absent AND `credentials == 0` should a separate explicit one-time initialization be approved (`credentials > 0` ALWAYS aborts!).
3. **Are `OWNER_ADMIN_TOKEN_HASH` Changes Avoidable?**
   - **Nuance:** To execute `/admin/v1/*` API tests in `Job C`/`D`/`E` without exposing a persistent owner admin token in GitHub Secrets, each test job replaces `OWNER_ADMIN_TOKEN_HASH` with a runner-local ephemeral hash (`EPHEM_HASH`) and scrambles it to an unknown random hash (`LOCK_HASH`) afterward — which disables any prior owner token until the owner manually runs `wrangler secret put OWNER_ADMIN_TOKEN_HASH --env staging`. Because this is destructive to interactive owner staging sessions, it is isolated to Gate 3 (awareness/lock readiness) and Gate 6 (post-run lockdown/optional re-bootstrap), and should never fire on aborted read-only/pre-deploy checks.

---

## Gate 1 — Fresh Staging Baseline & Write-Freeze Confirmation

- **Exact Action Authorized:** Execute read-only preflight checks (`Phase 5`: `gh run list`, Worker deployment inspection, Cloudflare Account/D1/KV identity check, `SELECT`-only D1 migration/count/budget/entity/settings/routing queries, KV key/TTL scan, secret names-only check) via `workflow_dispatch` `mode = read_only_preflight` + operator read-only `wrangler`/`gh` checks.
- **Resources Affected:** Read-only metadata & `SELECT` queries against `relaynest-staging`, `relaynest-db-staging` (`fa9d6e73-...`), `relaynest-kv-staging` (`da6b62e6-...`), and GitHub repository metadata.
- **Maximum Expected D1 Writes:** **`0`** (zero writes; `CLOUDFLARE_READONLY_API_TOKEN` has no `D1:Edit`).
- **KV Keys & TTL Effects:** **None (`0` puts/deletes)**. Inspects `models:public:v1` existence, value SHA-256, metadata SHA-256, and remaining expiration seconds.
- **Rollback / Recovery Plan:** None needed (strictly read-only).
- **Evidence Captured:**
  - GitHub Actions Run ID & URL, Job A `logs` & exported outputs (`preflight_ok`, `migrations_clean`, `incomplete_runs_count`, `existing_credentials_count`, `encryption_key_present`, `baseline_kv_models_public_*`, `baseline_counts_json`, `baseline_settings_json`, `baseline_routing_json`).
  - Latest `relaynest-staging` deployment UUID & UTC timestamp (`Created`), `d1_write_budget_daily` row (if any), and full KV key list.
- **Immediate Stop Conditions:**
  - Any active/in-progress staging workflow run or unrecovered `staging.verify.in_progress` row (`incomplete_runs_count > 0`).
  - Missing/mismatched migrations (`!= 0001..0004`) or existence of `0005_accounts.sql`.
  - Any unexpected existing `credentials > 0`, `gateway_clients > 0` without write freeze, `d1_write_budget_daily` effective writes `> 80`, OR `models:public:v1` with `0 < remainingSeconds < 2100`.

---

## Gate 2 — Isolated Staging Worker Deployment (Conditional — ONLY if `05890f7f` Not Yet Deployed)

- **Exact Action Authorized:** **IF AND ONLY IF** Gate 1 proves `relaynest-staging` deployment predates `05890f7f` (`16:11:50+05:30`), run an **isolated deployment-only** deploy of exact runtime commit `05890f7f34627d567445b689896aa5eb5e1e4243` via `pnpm exec wrangler deploy --env staging` (plus `GET /health` unauthenticated 0-write smoke check, avoiding `/admin/v1/session` or secret rotation here). **SKIP Gate 2 if Gate 1 proves `05890f7f` is already live.**
- **Resources Affected:** Cloudflare Worker script `relaynest-staging` ONLY (and passive `/health` read). D1 schema (`0001..0004`), KV namespace `da6b62e6...`, and Worker secrets (`CREDENTIAL_ENCRYPTION_KEY`, `OWNER_ADMIN_TOKEN_HASH`) remain **untouched**.
- **Maximum Expected D1 Writes:** **`0`** (`GET /health` is public zero-D1-write per `index.ts:53`). *(Note: if current coupled `Job B` runs instead of an isolated deploy step, `/admin/v1/session` writes `1` row to `rate_limit_windows` `admin:global`, which must be noted/cleaned before Gate 4!)*
- **KV Keys & TTL Effects:** **None (`0`)**.
- **Rollback / Recovery Plan:** Re-deploy previous known deployment version (`wrangler rollback` or deploy `857a37aa` / prior Worker bundle) if smoke `/health` returns `!= 200` or deployment fails.
- **Evidence Captured:** Exact runtime commit `05890f7f` checkout verification, `wrangler deploy --env staging` output & new Worker version UUID/timestamp, `GET /health` HTTP `200 { status: "ok" }`, and post-deploy read-only confirmation that `wrangler deployments list --env staging` shows the new version and D1 counts remain unchanged.
- **Immediate Stop Conditions:**
  - Checkout SHA `!= 05890f7f...`, `0005_accounts.sql` present, or `wrangler.toml` staging target mismatch (`relaynest-staging` / `fa9d6e73...` / `da6b62e6...`).
  - `wrangler deploy --env staging` exits non-zero or `GET /health != 200`.

---

## Gate 3 — Secret Readiness & Non-Destructive Key Verification (`preserve_existing_key`)

- **Exact Action Authorized:**
  1. Owner verifies/confirms GitHub `staging` Environment secrets (`CLOUDFLARE_STAGING_WRITE_API_TOKEN` scoped strictly to staging Worker/D1/KV, plus optional `STAGING_TEST_*` only if Gate 4B authorized) and reviewer rule (`HAVENORA1`).
  2. Verify `CREDENTIAL_ENCRYPTION_KEY` already exists on `relaynest-staging` (`encryption_key_present == true`) with `existing_credentials_count == 0`, selecting `existing_encryption_key_policy = preserve_existing_key` (NO overwrite/rotation!). Only if `CREDENTIAL_ENCRYPTION_KEY` is **missing** and `liveCredentialsCount === 0` would a separate sub-authorization initialize it once from valid 32-byte base64 `STAGING_CREDENTIAL_ENCRYPTION_KEY`.
  3. Owner explicitly acknowledges that subsequent test jobs (`Gate 4`) will temporarily set `OWNER_ADMIN_TOKEN_HASH` to ephemeral hashes and scramble it afterward (requiring manual owner re-bootstrap if interactive `/admin/v1` access is needed later).
- **Resources Affected:** GitHub Environment `staging` secret configuration; read-only check of Worker secrets + `credentials` count (`0` mutations if `preserve_existing_key`).
- **Maximum Expected D1 Writes:** **`0`**.
- **KV Keys & TTL Effects:** **None (`0`)**.
- **Rollback / Recovery Plan:** Zero changes if `preserve_existing_key`; if `OWNER_ADMIN_TOKEN_HASH` is later scrambled, owner manually runs `wrangler secret put OWNER_ADMIN_TOKEN_HASH --env staging` with a newly generated local SHA-256 hash.
- **Evidence Captured:** Secret names & types list (`CREDENTIAL_ENCRYPTION_KEY:secret_text`, `OWNER_ADMIN_TOKEN_HASH:secret_text` — ZERO values logged), `liveCredentialsCount == 0`, and `evaluateEncryptionKeyLifecycle()` decision JSON (`action: "KEEP_EXISTING_KEY"`).
- **Immediate Stop Conditions:**
  - `liveCredentialsCount > 0`, `preflightCredentialsCount !== liveCredentialsCount` (`CREDENTIAL_RACE_DETECTED`), `halt_if_existing_key` active while key exists, malformed base64 key, or any failure verifying write freeze.

---

## Gate 4 — Segregated Data-Mutating Verification (`Jobs C`, `D`, `E`)

Authorizing `Gate 4` should be done **sub-stage by sub-stage** (`4A -> 4B -> 4C -> 4D`) under confirmed exclusive staging write freeze (`confirm_staging_write_freeze = YES_STAGING_EXCLUSIVE_FREEZE`) and verified clean baseline:

### Sub-Gate 4A — `Job C` Admin API Tests (Default `enable_analytics_refresh_test = false`)
- **Action Authorized:** Execute `runJobCAdminTests` (`PacedAdminClient` `minIntervalMs = 2600`) covering `/health`, synthetic `1999-12-01`/`1999-12-10` usage summaries (`since=`), `/admin/v1/requests` filters/cursors, composite `(created_at, id)` tie pagination, `PATCH /keys/:id` + revoked `409`, `POST /providers/:id/reset-health`, non-mutating `generic_http` `/test`, and seeded `hosting_metrics` (`hmt_p1b_*`).
- **Resources Affected:** `relaynest-staging` (`OWNER_ADMIN_TOKEN_HASH` ephemeral/scramble, HTTP API), `relaynest-db-staging`, `relaynest-kv-staging` (`models:public:v1`).
- **Max Expected D1 Writes:** **`0` budgeted** (`d1_write_budget_daily` untouched); **~85–110 unbudgeted D1 physical writes** (key/provider/cred/audit/usage/gateway/hosting/rate-limit rows + cleanup deletes).
- **KV Effects:** `GET /v1/models` (`200`) writes `models:public:v1` (`TTL 300s`); `POST /providers` invalidates it; `cleanupAll()` restores exact pre-test baseline (or deletes if previously absent).
- **Rollback/Recovery:** In-process `finally -> cleanupAll()`, durable `audit_events` journal (`aud_<runId>`), fallback `Job G` recovery + `OWNER_ADMIN_TOKEN_HASH` `always()` scramble.
- **Evidence Captured:** `Job C` JSON output (`status: PASS`, `passed[]`, `analyticsRefreshExecuted: false`) + clean post-`Job C` `incomplete_runs_count == 0` check.
- **Immediate Stop Conditions:** Unclean `incomplete_runs` preflight, `KV_EXPIRATION_PREFLIGHT_FAILED` (`< 900s`), `ADMIN_RATE_LIMIT_EXHAUSTED`, `HOSTING_METRIC_OWNERSHIP_UNCERTAIN`, `CONCURRENT_KV_MODIFICATION_DETECTED`, or cleanup error.

### Sub-Gate 4B — `Job D` Provider Mock Tests (`enable_disposable_provider_keys = false`)
- **Action Authorized:** Execute `runJobDProviderTests` against owner HTTPS port-443 `mock_provider_base_url` ONLY (`mock` `401`, `403-json`, `403-waf`, `429`, `503`, `timeout`, `.invalid`, circuit open + `P2` fallback + SSE stream + `waitForBackgroundWritesSettled`).
- **Resources Affected:** `relaynest-staging` (ephemeral admin token + API), `relaynest-db-staging`, `relaynest-kv-staging`, owner HTTPS-443 mock origin (`0` real third-party AI API calls).
- **Max Expected D1 Writes:** **`0` budgeted** (assuming `security.d1_write_guard_enabled == false`, verified in Gate 1!); **~250–320 unbudgeted D1 physical writes** across 9 test providers/creds, models, group, gateway key, 3 gateway calls, alerts, audits, RL windows, and cleanup deletes. *(Prerequisite fix: ensure `Job D` snapshots `todayBudget` if guard could ever be `true`.)*
- **KV Effects:** Invalidates `models:public:v1` on provider/group/model/routing writes; `cleanupAll()` restores exact baseline value/metadata/TTL or confirms absent.
- **Rollback/Recovery:** `try/finally -> cleanupAll()`, journaled manifest (`Job G` replay), `OWNER_ADMIN_TOKEN_HASH` `always()` scramble.
- **Evidence Captured:** `Job D` JSON (`mockPassed[]`, `waf403ObservedBehavior`, `disposableProviders: SKIPPED`) + D1/KV cleanup pass.
- **Immediate Stop Conditions:** Non-HTTPS/non-443 mock URL, mock failure, `BACKGROUND_WRITE_TIMEOUT` (`>15s`), `KV_RESTORE_FAILED`, `CONCURRENT_KV_MODIFICATION_DETECTED`, or `OWNER_ADMIN_TOKEN_HASH` invalidation failure.

### Sub-Gate 4C (Optional Separate Sign-Off) — `Job D` Disposable Free-Tier Provider Keys
- **Action Authorized:** Run `Job D` with `enable_disposable_provider_keys = true` strictly for explicitly configured `STAGING_TEST_*` free-tier API keys.
- **Extra Side Effects & Risk:** Sends real outbound HTTPS requests to `openrouter.ai`, `api.groq.com`, `generativelanguage.googleapis.com`, `api.cerebras.ai` consuming real free-tier quota and potentially writing `quota_snapshots` / triggering WAF-403 `invalid` markings (`Quota` / provider billing risk if non-free key were mistakenly supplied!).
- **Immediate Stop Conditions:** Any non-free/production key detected, HTTP 402/billing response, external provider outage, or uncleaned `quota_snapshots` / `usage_events`.

### Sub-Gate 4D — `Job E` Bounded Synthetic D1 Write-Budget Tests (Isolated Staging D1 Confirmed)
- **Action Authorized:** Execute `runJobED1BudgetTests` with `confirm_isolated_staging_d1 = true` and `confirm_staging_write_freeze = YES_STAGING_EXCLUSIVE_FREEZE`.
- **Resources Affected:** **Globally** sets `security.d1_write_guard_enabled = true`, `plan.d1.rows_written_per_day = 300`, and `todayUtc` `observed_writes = 298` (`503` hard stop!) temporarily on `relaynest-staging` + `relaynest-db-staging`; creates synthetic `1999-12-10` budget & reservation rows.
- **Max Expected D1 Writes:** Budgeted peak reservation + prior writes **`<= 289`** (`preexisting <= 80 + E1 <= 45 + E2 <= 50 + E3 reserve 114`), safely below `hardStopCap = 298` (Daily CF Free Plan limit = `100,000`). Settled delta `~95–130` writes on `todayUtc` (cleaned/restored afterward) + `11` writes on `1999-12-10` + `~150` unbudgeted admin/setup/cleanup physical writes.
- **KV Effects:** Invalidates & restores `models:public:v1` (`TTL` preflight `>= 900s` / `2100s` checked before start).
- **Rollback/Recovery:** `try/finally -> cleanupAll()` restores `settings`, `routing_policies`, `1999-12-10`, and `todayUtc` *unless* concurrent writes trigger `CONCURRENT_BUDGET_WRITES_DETECTED` (fail-closed -> manual inspection / `Job G`).
- **Evidence Captured:** `Job E` JSON (`passed[]`), live `E1`/`E2`/`E3`/`E4`/`E5` observed/reserved budget measurements, zero post-`298` writes assertion.
- **Immediate Stop Conditions:** `existing_effective > 80` (`ABORT_BUDGET_PRECHECK_EXCEEDED`), `stream_max_duration_ms > 600_000`, `ABORT_UNEXPECTED_WRITE_GROWTH` (`E1 > 45`, `E2 > 50`, `pre-E3 + 114 > 298`, `post-E3 > 298`), `BACKGROUND_WRITE_TIMEOUT`, or `CONCURRENT_BUDGET_WRITES_DETECTED`.

---

## Gate 5 — Cleanup Verification & Owner-Authorized Recovery (`Job G` Conditional)

- **Exact Action Authorized:**
  - **Normal path (clean `Gate 4`):** Read-only check verifying `incomplete_runs_count == 0`, `active_reservations == 0`, and no leaked `gateway_requests`/`providers`/`settings` drift before running Gate 6 parity.
  - **Interrupted path (ONLY if Gate 4 aborted/cancelled/crashed leaving `staging.verify.in_progress`):** Owner explicitly authorizes `workflow_dispatch` `mode = recovery_cleanup`, `confirm_recovery_cleanup = CONFIRM_RECOVERY_CLEANUP_ONLY`, and exact `recovery_run_id = <runId>`.
- **Resources Affected:** `relaynest-staging` (ephemeral admin token + `DELETE /groups`, `PATCH /routing`, `PATCH /settings`), `relaynest-db-staging` (manifest-exact deletes & `1999-12-10`/`todayUtc` budget restore, journal `staging.verify.in_progress -> staging.verify.recovered`), `relaynest-kv-staging` (composite-fingerprint restore/delete), GitHub Actions Artifact (`phase1b-recovery-evidence-<runId>`, `30d` retention).
- **Max Expected D1 Writes:** `0` budgeted (`d1_write_budget_daily` not incremented by cleanup); proportional to tracked entities deleted/restored (`<= ~150` physical writes) + `1` journal status update.
- **KV Effects:** Restores pre-existing `models:public:v1` exact value/metadata/expiration (if `> now + 60s`), or deletes test-written key if fingerprint matches; fails closed (`CONCURRENT_KV_MODIFICATION_DETECTED` / `KV_RESTORE_FAILED`) otherwise.
- **Rollback / Recovery Plan:** Operations are idempotent (`exact-ID` deletes); evidence bundle is written and uploaded (`if: always()`) *before* deleting any rows so manual reconstruction/inspection remains possible if `Job G` itself fails partway (`recoverIncompleteRun` remains re-runnable until `staging.verify.recovered` is set).
- **Evidence Captured:** `phase1b-recovery-evidence-<runId>` JSON artifact (with `encrypted_secret` omitted!) + `Job G` output `{ status: "PASS", recoveredRunId, auditId }`.
- **Immediate Stop Conditions:** Missing/mismatched `recovery_run_id` (`INCOMPLETE_RUN_NOT_FOUND`), missing `CONFIRM_RECOVERY_CLEANUP_ONLY`, `HOSTING_METRIC_OWNERSHIP_UNCERTAIN`, `CONCURRENT_KV_MODIFICATION_DETECTED`, `CONCURRENT_BUDGET_WRITES_DETECTED`, `D1_BATCH_FAILED`, or `ADMIN_TOKEN_INVALIDATION_FAILED`.

---

## Gate 6 — Final Parity Audit & Post-Run Admin Lockdown (`Job F` + Optional Re-Bootstrap)

- **Exact Action Authorized:**
  1. Execute `Job F` parity & lockdown against fresh Gate 1/pre-Gate-4 baseline: scramble `OWNER_ADMIN_TOKEN_HASH` fail-closed, run `4` fail-closed `SELECT` parity checks (`incomplete_runs`, 18 table counts, `settings`, `routing_policies`), and run Cloudflare KV `models:public:v1` SHA-256 / metadata / TTL / natural-expiration parity verification.
  2. (Separate manual owner choice afterward): If the owner needs interactive `/admin/v1` access to staging later, owner locally runs:
     `TOKEN="rna_$(openssl rand -hex 24)"; HASH=$(printf "%s" "$TOKEN" | sha256sum | awk '{print $1}'); printf "%s" "$HASH" | pnpm --dir backend exec wrangler secret put OWNER_ADMIN_TOKEN_HASH --env staging`
- **Resources Affected:** `relaynest-staging` (`OWNER_ADMIN_TOKEN_HASH` secret), `relaynest-db-staging` (`SELECT` only), `relaynest-kv-staging` (`GET` only). (`CREDENTIAL_ENCRYPTION_KEY` strictly untouched.)
- **Maximum Expected D1 Writes:** **`0`** (read-only SQL parity queries).
- **KV Keys & TTL Effects:** **None (`0`)** (`GET` read-only check).
- **Rollback / Recovery Plan:** If `Job F` reports `PARITY_FAILED (...)`, inspect the drifted table/setting/KV diagnostic; do NOT blind-delete — run `Job G` if an incomplete journal exists or perform targeted manual diff against Gate 1 baseline. If `OWNER_ADMIN_TOKEN_HASH` invalidation failed, immediately manually re-bootstrap `OWNER_ADMIN_TOKEN_HASH` via Wrangler CLI.
- **Evidence Captured:** `POST-RUN CLEANLINESS, ROUTING & SETTINGS PARITY PASSED`, `POST-RUN KV ... PASSED` (or exact `EXPECTED_NATURAL_EXPIRATION` trace), zero `staging.verify.in_progress` rows, and verified `OWNER_ADMIN_TOKEN_HASH` randomization log (value masked).
- **Immediate Stop Conditions:** `ADMIN_TOKEN_INVALIDATION_FAILED`, any `PARITY_FAILED`, `UNEXPECTED_DATA_LOSS`, `KV_VALUE_DRIFT` / `KV_EXPIRATION_DRIFT` / `KV_METADATA_DRIFT`, or `incomplete_runs > 0`.
