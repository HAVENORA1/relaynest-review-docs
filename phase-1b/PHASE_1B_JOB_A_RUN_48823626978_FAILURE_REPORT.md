# RelayNest Phase 1B — Job A Only Run (`48823626978`) Report

**Date:** 2026-12-11 (IST / +05:30)  
**Repository:** `HAVENORA1/RelayNest` (`main` @ `1f9e215b1d22b875c4fd3b72fabb7e46fcb4cd0c`)  
**Dispatch Parameters Used:**
- `mode = read_only_preflight`
- `approved_backend_sha = 05890f7f34627d567445b689896aa5eb5e1e4243`
- `approved_harness_sha = 6574dfcc51e39fd52cf4115b080317cc0eb81598`
- Safe defaults preserved (`confirm_staging_deploy = PREVIEW_ONLY`, `confirm_staging_write_freeze = NO`, `confirm_isolated_staging_d1 = false`, `existing_encryption_key_policy = halt_if_existing_key`, `confirm_recovery_cleanup = PREVIEW_ONLY`)

---

## Required 7-Point Report

1. **Workflow Run ID and URL:**
   - **Run ID:** `48823626978`
   - **URL:** https://github.com/HAVENORA1/RelayNest/actions/runs/48823626978
   - **Triggered Event / Ref:** `workflow_dispatch` on `main` (`1f9e215b1d22b875c4fd3b72fabb7e46fcb4cd0c`)

2. **Job A Result:**
   - **`Job A` (`150118868025`):** **`completed` / `failure`** at **Step 2 (`Validate pinned SHA inputs fail-closed`)**.
   - **Steps 3–10 (`Checkout`, `Verify harness`, `wrangler.toml`, `Node/pnpm`, `Cloudflare identity`, `D1 inspect`):** **`skipped`**.
   - **Jobs B–G (`job_b_deploy_staging` .. `job_g_recovery_cleanup`):** All **`skipped`** (`0` staging deploys, `0` D1 writes, `0` secret writes).

3. **Cloudflare Account and Staging Identity Result:**
   - **Not reached** (Step 9 skipped due to Step 2 failing prior to repository checkout).
   - *Secret wiring note observed in Step 2 environment log:* Both `CLOUDFLARE_API_TOKEN: ***` (`secrets.CLOUDFLARE_READONLY_API_TOKEN`) and `CLOUDFLARE_ACCOUNT_ID: ***` resolved cleanly from GitHub Repository Secrets.

4. **D1 Migration Verification:**
   - **Not reached** (Step 10 skipped).

5. **Table Counts and Settings Snapshot:**
   - **Not reached** (Step 10 skipped).

6. **Incomplete Runs Count:**
   - **Not reached** (Step 10 skipped).

7. **Errors, Warnings & Verified Root Cause:**
   - **Exact Runner Error (from Job `150118868025` log at `2026-12-11T16:19:33.1745871Z`):**
     ```text
     ##[error]An error occurred trying to start process '/usr/bin/bash' with working directory '/home/runner/work/RelayNest/RelayNest/backend-runtime/backend'. No such file or directory
     ```
   - **Root Cause:**  
     In `.github/workflows/phase1b-staging-verify.yml`:
     - Line 96–98 sets job-level `defaults.run.working-directory: backend-runtime/backend` on `job_a_read_only_preflight`.
     - Step 2 (`Validate pinned SHA inputs fail-closed`, lines 113–130) runs **before** `actions/checkout@v4` creates `backend-runtime/backend` (lines 132–136), and does **not** override `working-directory: ${{ github.workspace }}` (unlike `harness_verify` on line 149).
     - Therefore the GitHub runner tries to `chdir` into a non-existent `backend-runtime/backend` directory when starting Step 2's shell.
   - **Full-Workflow Audit Across Jobs A–G (All 7 Jobs):**  
     Inspected every `run:` step in `.github/workflows/phase1b-staging-verify.yml`: **all other `run:` steps across Jobs A–G run `after_checkout = true`**. Step 2 in `job_a_read_only_preflight` is the **only** pre-checkout `run:` step missing `working-directory: ${{ github.workspace }}`.

---

## Proposed Minimal 1-Line Workflow Fix (Pending Owner Review & Approval)

Add `working-directory: ${{ github.workspace }}` to `Validate pinned SHA inputs fail-closed` in `.github/workflows/phase1b-staging-verify.yml` (on `verify/phase-1b-staging-harness`, plus add a regression check in `safety.ts` verifying no `run:` step before `actions/checkout` relies on `backend-runtime/backend`!):
- No change to backend runtime (`05890f7f`), migrations, or `Tikala`.
- Stopped without editing files, triggering another workflow, or modifying Cloudflare.
