# RelayNest Review Docs (`docs-only`)

Public, documentation-only repository for external AI & owner verification of RelayNest (`raw.githubusercontent.com` plain-text URLs with zero `robots.txt` block).

- **Scope:** Documentation & audit reports only (**zero secrets, tokens, private source code, or binaries**).
- **Source Repositories (Separate Dual-Repo Architecture):**
  - Backend: `HAVENORA1/RelayNest` (`main` `e554b79d157f12775dad43b8c63f8643a4122f8e` — workflow-only registration over immutable Phase 1B runtime `05890f7f34627d567445b689896aa5eb5e1e4243`; verification branch `verify/phase-1b-staging-harness` @ `dddfabda0ce60bee018ff64805e179b7345e2a72`)
  - Mobile (Private): `HAVENORA1/Tikala` (`main` `8e9979af99308d2d123fa9ed6cb1a96627a9fc31`, Flutter source `3c0123808dd15e8a34b7328fc5ee1b2db7e05930`)

## Phase 1B Review Package (`2026-12-11`) — Priority Links

1. **Phase 1B Workflow Registration & Read-Only Job A Fix Report (`main` `05890f7f` -> `e554b79d` single-path `.github/workflows/phase1b-staging-verify.yml` only; `verify/phase-1b-staging-harness` `2a6db6cd`/`dddfabda` pure `SELECT` D1 migration checks + `72/72` tests PASS; `Job A` NOT run yet):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_WORKFLOW_REGISTRATION_AND_READONLY_FIX_REPORT.md
2. **Phase 1B Job A Dispatch & `staging` Environment Readiness Report (`staging` Environment `30420287882` created with `HAVENORA1` reviewer & branch policy; pre-registration readiness & secret checklist):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_JOB_A_DISPATCH_AND_ENVIRONMENT_READINESS_REPORT.md
3. **Phase 1B Hardened Workflow YAML (`.github/workflows/phase1b-staging-verify.yml`, `1411` lines / `65993` bytes, `sha256` `c6c66b6031c8862f458a554cedaabc291a16bb1d3b1b245444ad4c167924e0c3`, identical on `main` & `verify/phase-1b-staging-harness`):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/phase1b-staging-verify.yml
4. **Phase 1B Final Review Correction Report (`verify/phase-1b-staging-harness` runnable `2a6db6cd` / report `dddfabda`, `72/72` local tests PASS):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_STAGING_HARNESS_FINAL_CORRECTION_REPORT.md
5. **Phase 1B Staging Harness Unified Patch (`05890f7f` -> `dddfabda`: workflow, CLI, safety, common, Jobs C/D/E scripts, 19 harness Vitest tests):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/phase1b_staging_harness_05890f7f.patch
6. **Phase 1B Verification Branch Final Push Report (initial `verify/phase-1b-staging-harness` push @ `4cc216de`, Option A Archival):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_VERIFICATION_BRANCH_FINAL_PUSH_REPORT.md
7. **Phase 1B Final Artifact Consistency Audit (prior `1eea6de6` / `4cc216de` 1292 vs 1386 root cause & byte-for-byte audit):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_FINAL_ARTIFACT_CONSISTENCY_AUDIT.md
8. **Phase 1B Prior Verification Branch Push Stop Report (pre-archival Pre-Push Check #7 stop record):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_VERIFICATION_BRANCH_PUSH_REPORT.md
9. **Phase 1B Initial Staging Harness Implementation Report (`4f97acb3`, earlier iteration):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_STAGING_HARNESS_IMPLEMENTATION_REPORT.md
10. **Phase 1B Dedicated Staging Workflow Design & Safety Review (Previous Design Verdict):**
    https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_STAGING_WORKFLOW_DESIGN_REVIEW.md
11. **Phase 1B Staging Preflight Audit & Test Plan (`NOT VERIFIED — INSUFFICIENT ACCESS` locally; test plan & blockers):**
    https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_STAGING_PREFLIGHT_AUDIT.md
12. **Phase 1B Merge Verification Report (Merged `main` `05890f7f`, CI Run `48766112247` PASS):**
    https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_MERGE_VERIFICATION_REPORT.md
13. **Phase 1B CI Verification Report (Feature Branch `9ee97ae0`, CI Run `48764910233` PASS):**
    https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_CI_VERIFICATION_REPORT.md
14. **Phase 1B Completion Report (Full Report + Exact `git diff` vs `857a37aa`):**
    https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_COMPLETION_REPORT.md
15. **Phase 1B Concise Summary (Root Causes, Fixes, Tests, Stage 0–4 Compatibility):**
    https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/PHASE_1B_SUMMARY.md
16. **Phase 1B Standalone Unified Patch (`857a37aa` -> `fix/phase-1b-backend-correctness`):**
    https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-1b/phase1b_857a37aa.patch

## Phase 0 Review Package (`2026-12-11`) — Priority Links

1. **Phase 0 Completion Report (Start Here for Phase 0 Verdict):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_0_COMPLETION_REPORT.md
2. **Account Architecture Phase A Design (Renumbered `0005_accounts.sql` + D1 Guard Reconciliation):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md
3. **API Contract (`docs/03-api-contract.md` w/ Confirmed §7.4 Envelopes):**
   https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/docs/03-api-contract.md
4. **Updated Progress & Verification Status:**
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PROGRESS.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/VERIFICATION_STATUS.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/README.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/HANDOFF.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PROJECT_CONTEXT.md
5. **Updated Audit Documents (`docs/audit/`):**
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/docs/audit/README.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/docs/audit/RELAYNEST_MASTER_PROGRESS.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/docs/audit/RELAYNEST_FULL_PROJECT_AUDIT.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/docs/audit/RELAYNEST_NEXT_IMPLEMENTATION_PLAN.md
6. **Updated Phase A / Phase 3 Alignment & Prototype Docs:**
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_A_DESIGN_CORRECTION_REPORT.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_A_REVISION_6_FINAL_CHANGELOG.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_A_REVISION_6_VALIDATION_REPORT.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_A_SQLITE_PROTOTYPE_TEST.sql
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_A_SQLITE_PROTOTYPE_TEST_REPORT.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_A_REVISION_3_VALIDATION_REPORT.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_A_REVISION_4_VALIDATION_REPORT.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/MASTER_PROMPT_V2_GAP_ALIGNMENT_AUDIT.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_3_API_CONTRACT.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_3_BACKEND_GAP_ANALYSIS.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_3_FLUTTER_IMPLEMENTATION_PLAN.md
   - https://raw.githubusercontent.com/HAVENORA1/relaynest-review-docs/main/phase-0/PHASE_3_REPOSITORY_INSPECTION.md
