# RelayNest Phase 1B — Job A Dispatch Eligibility & Staging Environment Readiness Report

**Date:** 2026-12-11 (IST / +05:30)  
**Target Repository:** `HAVENORA1/RelayNest` (`public`)  
**Authoritative Verification Branch:** `verify/phase-1b-staging-harness` (`4cc216de5659b60a8a9eea63043dbd330637cd07`)  
**Immutable `main` Baseline:** `05890f7f34627d567445b689896aa5eb5e1e4243`  
**Workflow Under Review:** `.github/workflows/phase1b-staging-verify.yml` (`mode: read_only_preflight`)  
**Repository Files Modified (`HAVENORA1/RelayNest`):** `0` (strictly zero repository files created or modified; `main` and `verify/phase-1b-staging-harness` untouched)

---

## Executive Verdict

- **Default branch name:** `main` (`05890f7f34627d567445b689896aa5eb5e1e4243`)
- **Can `Job A` (`mode: read_only_preflight`) be dispatched now?** **NO — BLOCKED**
- **Must `.github/workflows/phase1b-staging-verify.yml` first exist on the default branch (`main`)?** **YES** — confirmed via GitHub Actions REST API (`GET /repos/HAVENORA1/RelayNest/actions/workflows/phase1b-staging-verify.yml` returned **`404 Not Found`**). Selecting `verify/phase-1b-staging-harness` in the branch selector does **not** bypass GitHub's default-branch workflow registration requirement.
- **GitHub `staging` Environment creation result:** **CREATED & VERIFIED** (`id: 30420287882`, Required Reviewer: `HAVENORA1` [`id: 365828086`, `prevent_self_review: false`], custom deployment branch policy allowing only `main` and `verify/phase-1b-staging-harness`, `0` environment secrets added).
- **Read-only Cloudflare token (`CLOUDFLARE_READONLY_API_TOKEN`):** **ABSENT** from repository secrets — **SECOND BLOCKER** before `Job A` can succeed. Also verified a subtle Wrangler `4.172.1` risk (`wrangler d1 migrations list --remote` issues `CREATE TABLE IF NOT EXISTS d1_migrations(...)` before `SELECT`, see Section 5).

---

## 1. Repository Default Branch & Workflow Registration Verification

All checks below were executed strictly read-only (`GET` only; **zero** workflow dispatches):

| Check | Endpoint / Inspection | Observed Result |
|---|---|---|
| Repository metadata | `GET /repos/HAVENORA1/RelayNest` | `full_name: HAVENORA1/RelayNest`, `private: False`, `visibility: public`, `default_branch: main`, `owner: HAVENORA1` (`id: 365828086`) |
| Default branch tip | `GET /repos/HAVENORA1/RelayNest/branches/main` | `200`, `sha: 05890f7f34627d567445b689896aa5eb5e1e4243` |
| Verification branch tip | `GET /repos/HAVENORA1/RelayNest/branches/verify/phase-1b-staging-harness` | `200`, `sha: 4cc216de5659b60a8a9eea63043dbd330637cd07` |
| Workflow file on `main` | `GET .../contents/.github/workflows/phase1b-staging-verify.yml?ref=main` | **`404 Not Found`** (absent on `main`) |
| Workflow file on verification branch | `GET .../contents/.github/workflows/phase1b-staging-verify.yml?ref=verify/phase-1b-staging-harness` | **`200`**, `size: 64431` bytes, Git blob `sha: 57101cb6cd6ac0e51c70ab58edc27133e533010c` |
| Registered Actions workflows | `GET /repos/HAVENORA1/RelayNest/actions/workflows` | Only 2 workflows registered (both on `main`): `447827775` (`.github/workflows/backend-ci.yml`) and `447929244` (`.github/workflows/staging-verify.yml`) |
| Target workflow registration lookup | `GET /repos/HAVENORA1/RelayNest/actions/workflows/phase1b-staging-verify.yml` | **`404 Not Found`** |

### Why Branch Selection Alone Cannot Dispatch Job A

Per GitHub Actions `workflow_dispatch` documentation and confirmed directly by `404 Not Found` on `/actions/workflows/phase1b-staging-verify.yml`:

1. GitHub Actions only indexes and registers a `workflow_dispatch` workflow when `.github/workflows/<file>.yml` is present on the repository's **default branch (`main`)**.
2. Choosing a non-default branch in the UI *"Use workflow from"* selector (or passing `"ref": "verify/phase-1b-staging-harness"` to the API dispatch endpoint) only works **after** the workflow filename is registered from the default branch.
3. Until `.github/workflows/phase1b-staging-verify.yml` exists on `main`, neither GitHub UI nor GitHub API exposes a workflow ID to dispatch — so **`Job A` cannot be dispatched right now**.

### Governance Note on Preserving Immutable Backend Code (`05890f7f`)

In `.github/workflows/phase1b-staging-verify.yml`:
- Line 83 sets `EXPECTED_BACKEND_SHA: '05890f7f34627d567445b689896aa5eb5e1e4243'`.
- Line 117 enforces `inputs.approved_backend_sha == EXPECTED_BACKEND_SHA`.
- Lines 133–136 explicitly check out `backend-runtime` using `ref: ${{ inputs.approved_backend_sha }}` (NOT `github.sha`).
- Line 170 checks `git -C harness merge-base --is-ancestor "${EXPECTED_BACKEND_SHA}" "$HARNESS_SHA"`.

Because `phase1b-staging-verify.yml` checks out runtime source by pinned input SHA `05890f7f...` rather than default-branch `HEAD`, adding **only** `.github/workflows/phase1b-staging-verify.yml` to `main` (under explicit owner authorization) would keep the tested runtime code (`backend-runtime` @ `05890f7f`) and harness checkout (`harness` @ `1eea6de6`) intact. However, because `main` is currently frozen (`Do not modify main`), **no commit was added to `main`**; resolving this requires explicit owner authorization.

---

## 2. GitHub `staging` Environment Configuration

Before setup:
- `GET /repos/HAVENORA1/RelayNest/environments` returned `total_count: 0`.
- `GET /repos/HAVENORA1/RelayNest/environments/staging` returned `404 Not Found`.

Created and verified `staging` environment via `PUT /repos/HAVENORA1/RelayNest/environments/staging`:

| Property | Configured & Verified Value |
|---|---|
| Environment name / ID | `staging` / `30420287882` |
| Wait timer | `0` minutes |
| Required reviewers | `HAVENORA1` (`User`, `id: 365828086`, rule `id: 76197149`) |
| `prevent_self_review` | `false` *(allows sole owner `HAVENORA1` to approve their own dispatch of Jobs B–G)* |
| Deployment branch policy | `protected_branches: false`, `custom_branch_policies: true` (`branch_policy` rule `id: 76197150`) |
| Allowed deployment branches | `verify/phase-1b-staging-harness` (`id: 70521523`) and `main` (`id: 70521527`) only |
| Environment secrets (`GET .../staging/secrets`) | `total_count: 0` *(zero write secrets added)* |

**Job Isolation Check in `.github/workflows/phase1b-staging-verify.yml`:**
- `job_a_read_only_preflight` intentionally omits `environment: staging` (lines 91–101), so `Job A` cannot trigger Environment approval waits or read `staging` Environment write/encryption secrets.
- `job_b_deploy_staging`, `job_c_admin_api_tests`, `job_d_provider_tests`, `job_e_d1_budget_tests`, `job_f_post_run_lockdown`, and `job_g_recovery_cleanup` all require `environment: staging`.

---

## 3. Current GitHub Secrets Inventory (Names Only — Zero Secret Values Accessed)

| Scope | Endpoint Inspected | Observed Count & Names |
|---|---|---|
| Repository secrets | `GET /repos/HAVENORA1/RelayNest/actions/secrets` | `total_count: 2`: `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN` |
| Repository variables | `GET /repos/HAVENORA1/RelayNest/actions/variables` | `total_count: 0` |
| `staging` Environment secrets | `GET /repos/HAVENORA1/RelayNest/environments/staging/secrets` | `total_count: 0` |

**Note on existing `CLOUDFLARE_API_TOKEN`:**  
`.github/workflows/phase1b-staging-verify.yml` does **not** reference `secrets.CLOUDFLARE_API_TOKEN` anywhere (`CLOUDFLARE_API_TOKEN` is only used by legacy `.github/workflows/staging-verify.yml` on `main`). Once legacy `staging-verify.yml` is no longer needed, audit/remove the repo-level `CLOUDFLARE_API_TOKEN` so un-gated workflows on non-`staging` environments cannot access write credentials.

---

## 4. Exact Secret Placement Checklist (All Secrets Referenced by Workflow)

Verified against every `secrets.*` reference in `.github/workflows/phase1b-staging-verify.yml`:

| Secret Name | Required GitHub Location | Used By Jobs | Current Status | Action Required |
|---|---|---|---|---|
| `CLOUDFLARE_ACCOUNT_ID` | **Repository** Actions secret | Job A, Jobs B–G | **PRESENT** | None (keep at Repository scope; verify value equals intended staging Cloudflare account) |
| `CLOUDFLARE_READONLY_API_TOKEN` | **Repository** Actions secret | `job_a_read_only_preflight` only | **ABSENT** | Create custom **read-only** Cloudflare API token (scopes in Section 5) and add at **Repository** scope before running Job A |
| `CLOUDFLARE_STAGING_WRITE_API_TOKEN` | **`staging` Environment** secret **ONLY** | Jobs B, C, D, E, F, G | **ABSENT** *(withheld by rule)* | **Do NOT add yet.** Only create & add under `Environment: staging` when owner authorizes Jobs B–G (`full_staging_verify`) |
| `STAGING_CREDENTIAL_ENCRYPTION_KEY` | **`staging` Environment** secret **ONLY** | Job B (if `preserve_existing_key`) | **ABSENT** *(future)* | Required only when running Jobs B–G with existing encrypted credentials or key policy |
| `STAGING_TEST_OPENROUTER_KEY` *(optional)* | **`staging` Environment** secret **ONLY** | Job D (`enable_disposable_provider_keys=true`) | **ABSENT** *(optional)* | Add only when live disposable-key tests are enabled |
| `STAGING_TEST_GROQ_KEY` *(optional)* | **`staging` Environment** secret **ONLY** | Job D (`enable_disposable_provider_keys=true`) | **ABSENT** *(optional)* | Same as above |
| `STAGING_TEST_GEMINI_KEY` *(optional)* | **`staging` Environment** secret **ONLY** | Job D (`enable_disposable_provider_keys=true`) | **ABSENT** *(optional)* | Same as above |
| `STAGING_TEST_CEREBRAS_KEY` *(optional)* | **`staging` Environment** secret **ONLY** | Job D (`enable_disposable_provider_keys=true`) | **ABSENT** *(optional)* | Same as above |

---

## 5. Verification of `CLOUDFLARE_READONLY_API_TOKEN` Permissions Against Job A & Cloudflare API

Every Cloudflare API call and Wrangler command in `job_a_read_only_preflight` (lines 248–425 of `.github/workflows/phase1b-staging-verify.yml`) was audited against Cloudflare REST API permission requirements and locally installed `wrangler@4.172.1`:

| Workflow Line(s) | Exact Call / Command in Job A | Underlying Cloudflare REST API Endpoint | Required Read-Only Permission |
|---|---|---|---|
| 257–258 | `curl -sf .../accounts/${CLOUDFLARE_ACCOUNT_ID}` | `GET /accounts/{account_id}` | **`Account -> Account Settings -> Read`** |
| 269–270 | `curl -sf .../d1/database/${EXPECTED_D1_UUID}` | `GET /accounts/{account_id}/d1/database/{uuid}` | **`Account -> D1 -> Read`** |
| 284–285 | `curl -sf .../storage/kv/namespaces?per_page=100&page=...` | `GET /accounts/{account_id}/storage/kv/namespaces` | **`Account -> Workers KV Storage -> Read`** |
| 310 | `pnpm exec wrangler deployments list --env staging` | `GET /accounts/{account_id}/workers/scripts/{worker}/deployments` + `/versions/{version_id}` | **`Account -> Workers Scripts -> Read`** |
| 314–315 | `curl -sf .../workers/scripts/${EXPECTED_WORKER_NAME}/secrets` | `GET /accounts/{account_id}/workers/scripts/{script_name}/secrets` *(secret names & types only; Cloudflare never exposes secret values)* | **`Account -> Workers Scripts -> Read`** |
| 347, 367, 380, 414 | `pnpm exec wrangler d1 execute ... --remote --env staging --json --command "SELECT ..."` | `GET /d1/database/{name_or_id}` + `POST /d1/database/{uuid}/query` (`SELECT` only) | **`Account -> D1 -> Read`** *(per Cloudflare Query D1 Database API docs, `D1 Read` accepts `SELECT` read-only queries)* |
| **336** | **`pnpm exec wrangler d1 migrations list "${EXPECTED_D1_NAME}" --remote --env staging`** | Calls `initMigrationsTable()` -> `POST /d1/database/{uuid}/query` with **`CREATE TABLE IF NOT EXISTS "d1_migrations"(...)`** | **RISK FLAGGED BELOW** |

### Verified `wrangler d1 migrations list --remote` Read-Only Compatibility Risk

Inspecting locally installed `wrangler@4.172.1` (`cli.js`, `d1/migrations/list` -> `initMigrationsTable`) confirms that `wrangler d1 migrations list --remote` **always** attempts `CREATE TABLE IF NOT EXISTS "d1_migrations"(...)` via `POST /accounts/{account_id}/d1/database/{uuid}/query` before querying pending migrations.

According to Cloudflare D1 documentation, schema-altering SQL (`CREATE TABLE`) on `/d1/database/{database_id}/query` can fail authorization if the token has only `D1:Read` rather than `D1:Write` (`D1:Edit`). Because live Cloudflare was untouched in this task, exact runtime behavior on `relaynest-db-staging` was not executed here.

- **Recommendation:** Keep `CLOUDFLARE_READONLY_API_TOKEN` strictly read-only (`Account Settings:Read`, `Workers Scripts:Read`, `Workers KV Storage:Read`, `D1:Read` — plus account-scoped resources filtered cleanly to the staging account). Do **not** upgrade it to `D1:Edit`. If Job A fails at line 336 with a D1 permission error on its first read-only run, replace line 336 (`wrangler d1 migrations list`) in the harness with a pure `SELECT` check against `d1_migrations` (which line 347 already executes) compared against `backend/migrations/*.sql`.

---

## 6. Remaining Blockers Summary & Safety Confirmation

### Remaining Blockers Before `Job A` (`mode: read_only_preflight`) Can Run

1. **GitHub Actions Workflow Default-Branch Registration (Hard Blocker):**  
   `.github/workflows/phase1b-staging-verify.yml` exists only on `verify/phase-1b-staging-harness` (`4cc216de`) and returns `404 Not Found` on default branch `main` (`05890f7f`), so GitHub Actions does not list or permit `workflow_dispatch` (`/actions/workflows/phase1b-staging-verify.yml` returns `404`). Owner authorization is required to either add the workflow file to `main` (keeping `EXPECTED_BACKEND_SHA` / `approved_backend_sha` pinned to `05890f7f` for code checkout) or adjust default-branch workflow registration policy.
2. **Missing Repository Read-Only Secret (Hard Blocker):**  
   `CLOUDFLARE_READONLY_API_TOKEN` is absent from Repository secrets (`CLOUDFLARE_ACCOUNT_ID` is present). Owner must create the least-privilege Cloudflare token (`Account Settings:Read`, `Workers Scripts:Read`, `Workers KV Storage:Read`, `D1:Read`) and add it to Repository secrets as `CLOUDFLARE_READONLY_API_TOKEN`.
3. **Potential Non-Fatal Risk to Watch on First Run:**  
   `wrangler d1 migrations list --remote` (workflow line 336) executes `CREATE TABLE IF NOT EXISTS d1_migrations(...)` under `wrangler@4.172.1`, which may be rejected by strict `D1:Read`. *(Only affects line 336; resolvable with a pure `SELECT` replacement if encountered.)*

### Safety & Non-Mutation Confirmations

- **Zero workflows triggered** (`POST .../dispatches` never called; Actions runs on `verify/phase-1b-staging-harness` remain `0`).
- **Zero Cloudflare changes** (no Wrangler commands, API mutations, D1 changes, KV changes, or deployments performed).
- **Zero write secrets added** (`staging` Environment has `0` secrets; only the protected `staging` Environment object + `HAVENORA1` required reviewer + `main`/`verify/phase-1b-staging-harness` branch policy were created).
- **`main` untouched** (`05890f7f34627d567445b689896aa5eb5e1e4243`).
- **Zero PRs / merges created** (`OPEN_PRS: count=0`).
- **Zero `HAVENORA1/RelayNest` repository files modified** (`git status --porcelain --untracked-files=all` empty).
