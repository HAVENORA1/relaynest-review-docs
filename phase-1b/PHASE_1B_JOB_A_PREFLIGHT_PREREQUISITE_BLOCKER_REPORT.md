# RelayNest Phase 1B — Job A Dispatch Pre-Check & Missing Secret Blocker Report

**Date:** 2026-12-11 (IST / +05:30)  
**Repository:** `HAVENORA1/RelayNest` (`https://github.com/HAVENORA1/RelayNest`)  
**Registered Workflow:** `.github/workflows/phase1b-staging-verify.yml` (`id: 449917734`, `state: active`, `sha256: 9fcfd1605b7eb22a3796ca756696e6548e6ef0d246e57fbfcba57d4b1d2f3416`)  
**Main Branch:** `1f9e215b1d22b875c4fd3b72fabb7e46fcb4cd0c` *(runtime preserved at `05890f7f34627d567445b689896aa5eb5e1e4243`)*  
**Verification Branch:** `verify/phase-1b-staging-harness` (`6574dfcc51e39fd52cf4115b080317cc0eb81598`)  
**Status:** **STOPPED PRIOR TO DISPATCH — Waiting on Owner Repository Secret `CLOUDFLARE_READONLY_API_TOKEN` (`0` Job A runs triggered).**

---

## 1. Live Pre-Dispatch API Check Observed

Verified via read-only GitHub REST API before dispatching `Job A`:

| Check | Endpoint | Observed Result |
|---|---|---|
| Repository secrets (names only) | `GET /repos/HAVENORA1/RelayNest/actions/secrets` | `200`: `['CLOUDFLARE_ACCOUNT_ID', 'CLOUDFLARE_API_TOKEN']` — **`CLOUDFLARE_READONLY_API_TOKEN` is ABSENT** |
| Registered workflow | `GET /repos/HAVENORA1/RelayNest/actions/workflows/phase1b-staging-verify.yml` | `200`: `id: 449917734`, `name: RelayNest Phase 1B Staging Verification`, `state: active` |
| Workflow run count | `GET /repos/HAVENORA1/RelayNest/actions/workflows/phase1b-staging-verify.yml/runs` | `200`: **`total_count: 0`** *(no run triggered)* |
| `staging` Environment secrets | `GET /repos/HAVENORA1/RelayNest/environments/staging/secrets` | `200`: **`[]`** *(zero write secrets added)* |

### Why Execution Stopped Cleanly

Per the owner authorization prerequisite (`CLOUDFLARE_READONLY_API_TOKEN must be configured as a GitHub Repository Secret`) and `.github/workflows/phase1b-staging-verify.yml` line 100 & line 253 (`CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_READONLY_API_TOKEN }}` -> `test -n "${CLOUDFLARE_API_TOKEN:-}"`), dispatching `Job A` right now would guarantee an immediate failure. Rather than triggering an unnecessary failed run, dispatch was held cleanly with zero mutations.

---

## 2. Exact Owner Action Checklist to Unblock Job A

1. **Create Least-Privilege Read-Only Cloudflare API Token** (Cloudflare Dashboard -> Profile / Account -> API Tokens -> Create Token -> Custom token):
   - **Account Resources:** Include -> Specific account matching `CLOUDFLARE_ACCOUNT_ID`
   - **Permissions (strictly read-only):**
     - `Account` -> `Account Settings` -> `Read`
     - `Account` -> `Workers Scripts` -> `Read`
     - `Account` -> `Workers KV Storage` -> `Read`
     - `Account` -> `D1` -> `Read`
   - **Forbidden Permissions (do NOT grant):** `D1:Edit`, `Workers Scripts:Edit`, `Workers KV Storage:Edit`, or any write permission.
2. **Add Repository Secret in GitHub:**  
   Go to `HAVENORA1/RelayNest` -> **Settings** -> **Secrets and variables** -> **Actions** -> **Repository secrets** -> **New repository secret**:
   - **Name:** `CLOUDFLARE_READONLY_API_TOKEN`
   - **Scope:** **Repository secret** *(NOT inside the `staging` Environment, because `job_a_read_only_preflight` intentionally omits `environment: staging`)*.

---

## 3. Ready Dispatch Parameters (Once Owner Confirms Secret Added)

Once the owner confirms `CLOUDFLARE_READONLY_API_TOKEN` has been added, `Job A` (`mode: read_only_preflight`) is ready to dispatch via `.github/workflows/phase1b-staging-verify.yml` with:
- `mode = read_only_preflight`
- `approved_backend_sha = 05890f7f34627d567445b689896aa5eb5e1e4243`
- `approved_harness_sha = 6574dfcc51e39fd52cf4115b080317cc0eb81598`
- Safe defaults preserved (`confirm_staging_deploy = PREVIEW_ONLY`, `confirm_staging_write_freeze = NO`, `confirm_isolated_staging_d1 = false`, `existing_encryption_key_policy = halt_if_existing_key`, `confirm_recovery_cleanup = PREVIEW_ONLY`)
- Strict non-mutation maintained: Jobs B–G skipped, zero deploys, zero Cloudflare secret/D1 writes, `Tikala` untouched.
