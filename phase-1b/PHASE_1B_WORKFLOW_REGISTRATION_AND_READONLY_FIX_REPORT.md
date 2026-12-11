# RelayNest Phase 1B — Read-Only Job A Fix & Main Workflow Registration Report

**Date:** 2026-12-11 (IST / +05:30)  
**Repository:** `HAVENORA1/RelayNest` (`https://github.com/HAVENORA1/RelayNest`)  
**Authoritative Backend Runtime Baseline (`EXPECTED_BACKEND_SHA`):** `05890f7f34627d567445b689896aa5eb5e1e4243`  
**Status:** **COMPLETE — Ready for owner `CLOUDFLARE_READONLY_API_TOKEN` setup and `Job A` authorization (`Job A` NOT run yet).**

---

## 1. Commit & Branch Inventory

| Branch / Artifact | Old SHA | New SHA | Scope |
|---|---|---|---|
| **`main`** | `05890f7f34627d567445b689896aa5eb5e1e4243` | **`e554b79d157f12775dad43b8c63f8643a4122f8e`** | Single-path addition of `.github/workflows/phase1b-staging-verify.yml` only |
| **`verify/phase-1b-staging-harness`** *(code/workflow commit)* | `4cc216de5659b60a8a9eea63043dbd330637cd07` *(prior runnable `1eea6de6a0cd9cbb1ade61728d65b4c6bb3aee81`)* | **`2a6db6cddc55cd087b0e49d687cbd12fa738cdeb`** | Read-only `SELECT`-only D1 migration inspection in workflow, `safety.ts` policy/helpers, and 2 regression tests |
| **`verify/phase-1b-staging-harness`** *(head w/ report sync)* | `4cc216de5659b60a8a9eea63043dbd330637cd07` | **`dddfabda0ce60bee018ff64805e179b7345e2a72`** | Updated `PHASE_1B_STAGING_HARNESS_FINAL_CORRECTION_REPORT.md` |
| **Canonical Workflow (`.github/workflows/phase1b-staging-verify.yml`)** | `2a95ae8f7c5edd4c77217a073cc69a7bb33cb0f7f2edf6e3ac375f95d1632545` (`1386` lines / `64431` bytes) | **`c6c66b6031c8862f458a554cedaabc291a16bb1d3b1b245444ad4c167924e0c3`** (`1411` lines / `65993` bytes) | Byte-for-byte identical across `main` (`e554b79d`) and `verify/phase-1b-staging-harness` (`dddfabda`) |

---

## 2. Phase 1 — Read-Only `SELECT`-Only D1 Migration Inspection Fix

Changes committed on `verify/phase-1b-staging-harness` (`2a6db6cddc55cd087b0e49d687cbd12fa738cdeb`):

1. **Removed `wrangler d1 migrations list --remote`** from `.github/workflows/phase1b-staging-verify.yml` (`job_a_read_only_preflight`, step `db_inspect`) so Wrangler never issues `CREATE TABLE IF NOT EXISTS "d1_migrations"(...)` under a read-only token.
2. **Replaced with pure `SELECT`-only queries (`wrangler d1 execute --remote --env staging --json`):**
   - Query 1: `SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'd1_migrations';`
   - Query 2: `SELECT id, name FROM d1_migrations ORDER BY id ASC;`
3. **Fail-closed verification:**
   - Rejects uncertain, non-single-batch, malformed, or `success !== true` responses.
   - Rejects missing `d1_migrations` table, null/empty migration names, local `migrations/*.sql` mismatch, missing rows, or unexpected rows.
   - Enforces exact ordered sequence: `0001_init.sql`, `0002_seed_defaults.sql`, `0003_circuit_window.sql`, `0004_d1_write_budget.sql`.
   - Zero `CREATE`, `INSERT`, `UPDATE`, `DELETE`, `ALTER`, or `DROP` statements exist in Job A; `CLOUDFLARE_READONLY_API_TOKEN` requires only `Account Settings:Read`, `Workers Scripts:Read`, `Workers KV Storage:Read`, `D1:Read` (never `D1:Edit`).
4. **Harness safety helpers & regression tests added:**
   - `backend/scripts/phase1b-staging/safety.ts`: Added `EXPECTED_APPLIED_MIGRATIONS`, `auditJobAMigrationInspectionReadOnly()` (integrated into `auditWorkflowSecurityPolicy()`), and `verifyReadOnlyD1MigrationResponses()`.
   - `backend/tests/phase1b-staging-harness.test.ts`: Added 2 regression tests proving Job A issues pure `SELECT` queries, rejects `wrangler d1 migrations`, rejects `D1:Edit`/`D1:Write` and mutating/stacked SQL, and fails closed on missing tables, missing/unexpected rows, local mismatch, and uncertain D1 query responses.

---

## 3. Phase 2 — Harness Verification Results

All checks passed locally in `backend/` after the final edits (`0` edits to `backend/src/**` or `backend/migrations/**`):

| Check | Exact Command / Scope | Observed Outcome |
|---|---|---|
| **TypeScript Typecheck** | `pnpm typecheck` (`tsc -p tsconfig.json --noEmit && tsc -p tsconfig.test.json --noEmit`) | **PASS** (`0` errors) |
| **Standalone Harness `tsc` Emit** | `./node_modules/.bin/tsc scripts/phase1b-staging/*.ts --outDir "$SCRATCH" --rootDir scripts/phase1b-staging --module commonjs --moduleResolution node --target ES2022 --strict --noUncheckedIndexedAccess --esModuleInterop --skipLibCheck` | **PASS** (`cli.js`, `common.js`, `job-c-admin.js`, `job-d-provider.js`, `job-e-d1-budget.js`, `safety.js` emitted cleanly) |
| **Full Vitest Suite** | `pnpm test` (`vitest run`) | **PASS** (**11/11** test files, **72/72** tests passed: **53** existing backend tests + **19** in `tests/phase1b-staging-harness.test.ts`; `0` failed, `0` skipped) |
| **YAML Validation** | `js-yaml@4.3.2` strict load of `.github/workflows/phase1b-staging-verify.yml` | **PASS** (`on: ['workflow_dispatch']`, `7` jobs parsed cleanly; `DEFAULT_BACKEND_SHA == ENV_EXPECTED_BACKEND_SHA == 05890f7f34627d567445b689896aa5eb5e1e4243`) |
| **Workflow SHA-256 & Size** | `sha256sum` / `wc -c` / `wc -l` on `.github/workflows/phase1b-staging-verify.yml` | **`c6c66b6031c8862f458a554cedaabc291a16bb1d3b1b245444ad4c167924e0c3`** (`65993` bytes, `1411` lines) |
| **Canonical Patch Consistency** | `git diff --binary 05890f7f34627d567445b689896aa5eb5e1e4243..dddfabda0ce60bee018ff64805e179b7345e2a72` extracted `.github/workflows/phase1b-staging-verify.yml` vs local file | **PASS** (`PATCH_WF_BYTES=65993`, `PATCH_WF_SHA256=c6c66b6031c8862f458a554cedaabc291a16bb1d3b1b245444ad4c167924e0c3`, byte-for-byte identical) |

---

## 4. Phase 3 — Main Workflow Registration & Exact Diff Proof

- **Main Commit Added:** `e554b79d157f12775dad43b8c63f8643a4122f8e` (`ci(staging): register read-only Phase 1B preflight workflow on main`, parent `05890f7f34627d567445b689896aa5eb5e1e4243`)
- **Exact `git diff --name-only 05890f7f34627d567445b689896aa5eb5e1e4243..e554b79d157f12775dad43b8c63f8643a4122f8e`:**
  ```text
  .github/workflows/phase1b-staging-verify.yml
  ```
  *(Exactly 1 changed path; verified `git show --stat e554b79d` -> `1 file changed, 1411 insertions(+)`.)*
- **Exact Harness Diff vs `05890f7f` (`05890f7f..dddfabda`):**
  ```text
  A .github/workflows/phase1b-staging-verify.yml
  A PHASE_1B_STAGING_HARNESS_FINAL_CORRECTION_REPORT.md
  A PHASE_1B_STAGING_HARNESS_IMPLEMENTATION_REPORT.md
  A backend/scripts/phase1b-staging/cli.ts
  A backend/scripts/phase1b-staging/common.ts
  A backend/scripts/phase1b-staging/job-c-admin.ts
  A backend/scripts/phase1b-staging/job-d-provider.ts
  A backend/scripts/phase1b-staging/job-e-d1-budget.ts
  A backend/scripts/phase1b-staging/safety.ts
  A backend/tests/phase1b-staging-harness.test.ts
  ```
  *(Zero frozen paths changed: `FROZEN_CNT=0`.)*

---

## 5. Runtime Baseline, Actions, Secrets & Cloudflare Proofs

### A. Proof Runtime Baseline Remains `05890f7f34627d567445b689896aa5eb5e1e4243`
1. Git tree/blob hashes on `main` (`05890f7f` vs `e554b79d`) are **byte-for-byte identical**:
   - `backend/src`: `b5a87b6804c54b67fb56b6a80f9e0300568424a1`
   - `backend/migrations`: `241866dbdd8d0100655dd7f87758341084fbf87a`
   - `docs/00-master-spec.md`: `d4637c949468b093fcfb7759a12936cce944924e`
   - `.github/workflows/staging-verify.yml`: `f79760935f50d0dc9ecf9577ca324c9e303d9d0`
   - `.github/workflows/backend-ci.yml`: `86c38d4e401ababeebbb4ae49efc95874e69825a`
2. Registered `.github/workflows/phase1b-staging-verify.yml` keeps `EXPECTED_BACKEND_SHA: '05890f7f34627d567445b689896aa5eb5e1e4243'`, pins `approved_backend_sha` validation to that SHA, and checks out `backend-runtime` via `ref: ${{ inputs.approved_backend_sha }}` (never `github.sha`).
3. Mobile repo `HAVENORA1/Tikala` `main` remains untouched at `8e9979af99308d2d123fa9ed6cb1a96627a9fc31`.

### B. Proof Workflow Registration & Actions Non-Trigger
- `GET /repos/HAVENORA1/RelayNest/actions/workflows/phase1b-staging-verify.yml` -> **`200`** (`id: 449917734`, `name: RelayNest Phase 1B Staging Verification`, `state: active`).
- `GET /repos/HAVENORA1/RelayNest/actions/workflows/phase1b-staging-verify.yml/runs` -> **`200` (`total_count: 0`)** — **zero** `phase1b-staging-verify.yml` / `Job A` dispatches occurred.
- *Webhook transparency note:* Pushing `e554b79d` to `main` caused GitHub's pre-existing `on: push: branches: [main]` rule in untouched `.github/workflows/backend-ci.yml` to run CI check **`48802613225`** (`RelayNest Backend CI`, `event: push`, **`status: completed` / `conclusion: success`**, `https://github.com/HAVENORA1/RelayNest/actions/runs/48802613225`), which executes only static/local Typecheck + Vitest + Workerd + Wrangler dry-run (zero deploys/Cloudflare access). No manual Actions trigger was invoked.

### C. Proof No Cloudflare Mutation, Secret Addition, Merge, or PR Occurred
- `OPEN_PRS`: **`0`** (`verify/phase-1b-staging-harness` was not merged into `main`).
- `REPO_SECRETS`: Unchanged at `['CLOUDFLARE_ACCOUNT_ID', 'CLOUDFLARE_API_TOKEN']` (`CLOUDFLARE_READONLY_API_TOKEN` not added yet).
- `STAGING_ENV_SECRETS`: **`0`** (zero write secrets added).
- Zero Wrangler remote commands, zero Cloudflare REST mutations, and zero deployments were executed.
