# RelayNest — Phase A Revision 4 Final Validation Report

> **Revision 5 Metric C Supersedence Note (2026-12-11):** Frozen `container.ts:120` (`att.attempts * 4`) inspection, full B-tree `rows_written` math, graduated Free-tier protection (`W1–W3`), `CASE 7` sequential simulation wording, and Phase E `workerd` Metric C runtime tests are superseded by [`PHASE_A_REVISION_5_VALIDATION_REPORT.md`](./PHASE_A_REVISION_5_VALIDATION_REPORT.md) and [`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`](./ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md).

- **Date:** 2026-12-11
- **Mode:** **DESIGN AND DOCUMENTATION ONLY** (No implementation code changed; Phase B–H **NOT** started)
- **Evaluated Spec:** [`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`](./ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md) (**Revision 4**)

---

## 1. D1 Budget & Cloudflare Limits Verification (`Verified` vs Official Docs / `Designed` Paths)

| Check | Result | Verification Basis |
|---|---|---|
| **Official Cloudflare D1 & Workers Limits** | **PASS (`Verified`)** | Cross-checked against official Cloudflare Workers & D1 documentation (`developers.cloudflare.com`): **Queries/invocation (Metric A):** `50` Workers Free (`Too many API requests by single Worker invocation`), `1,000` Workers Paid; **`db.batch([...])` exception:** counts as **1 query** toward invocation limit (per-statement caps `100 KB` SQL, `100` bound params, `30s` duration, `50 MB` result still apply); **Free Worker total subrequests:** `50` (`fetch` + KV + R2 + D1). **D1 Billing (Metric C):** Free `5,000,000 rows_read/day`, `100,000 rows_written/day` (`00:00 UTC` reset); Paid `25B rows_read/mo`, `50M rows_written/mo`; `rows_written` includes secondary index updates. |
| **Unbatched Legacy Code Audit (`<= 87` calls)** | **CONFIRMED & FIXED (`Verified` in code / `Designed` fix)** | Inspected `auth.middleware.ts`, `rate-limit.middleware.ts`, `rate-limit.service.ts:128-190`, `gateway.routes.ts:34-37`, `execution.service.ts:56-73`, `routing.service.ts`, `alerts.service.ts`, `quota.service.ts`, and `container.ts:105-136`: unbatched `settings.getRaw()` (`12` individual SELECTs) + unbatched routing/failure/alert/quota calls reached `87` D1 API calls on `N=5`. Revision 4 `§5.3` adds shared `settings.listAll()` cache + 4 batch points with **zero public API breakage**. |
| **Separated Metrics A / B / C Scenarios (`§5.4`)** | **PASS (`Designed`, arithmetic checked)** | **Metric A (API Calls):** `4–6` (`N=0`), `6` (`N=1` warm `M=0`), `10` (`N=1` + `M=2`), `7` (`N=1` half-open), `14` (`N=5` multi-acct), **`23`** (`N=5` all failing OR `N=5` worst-case w/ circuit open + half-open win + `M=2` quotas + guard) -> budget **`<= 25` D1 API calls** (`25`-query safety margin under Free `50`; `23 D1 + 5 fetch + 1 KV = 29 <= 50` Free subrequests). **Metric B (`totalChanges`):** `2` (`N=0`), `4` (`N=1` warm; `9` cold), `7–8` (`N=1` half-open warm), `20` (`N=5` isolated warm), `44` (`N=5` exhausted), **`45` (`M=0`) / `49` (`M=2`)** worst-case. **Metric C:** secondary index write amplification documented (`usage_events` `7` indexes) with `d1_write_guard` + default `1` protections. |

---

## 2. Reproducible SQLite Prototype Evidence (`Verified` on Local SQLite Engines)

| Artifact / Check | Result | Details |
|---|---|---|
| [`PHASE_A_SQLITE_PROTOTYPE_TEST.sql`](./PHASE_A_SQLITE_PROTOTYPE_TEST.sql) & [`PHASE_A_SQLITE_PROTOTYPE_TEST_REPORT.md`](./PHASE_A_SQLITE_PROTOTYPE_TEST_REPORT.md) | **PASS (`9/9` cases)** | Executed on both **`sqlite3 3.44.5`** (`CLI`) and **`Node v26.13.1` / `node:sqlite 3.54.1`** (`BEGIN IMMEDIATE ... COMMIT / ROLLBACK`). Proves: composite `(account_id, provider_id)` FK (`CASE 1`), `ON DELETE RESTRICT` (`CASE 2`), empty `selected_accounts` INSERT/UPDATE trigger blocks (`CASE 3`, `CASE 3B`), cross-provider `mae` trigger block (`CASE 4`), deleting last eligible Account rolling back prior `credentials` move (`CASE 5`), safe insert-before-prune eligibility swap + reassign/delete (`CASE 6`), `confirm_last_account=false` batch rollback (`CASE 7`), and trigger-safe `deleteWithChildren` order leaving `PRAGMA foreign_key_check = 0` rows (`CASE 8`). |
| **Cloudflare `workerd` & Remote D1** | **`NOT EXECUTED`** | Local environment is `android arm64`; `workerd` parity (`backend/tests/workers/workerd-smoke.test.ts` testing `json()` conditional rollback and real `meta.rows_written`) runs on Linux CI in Phase B. |

---

## 3. Cross-Document Consistency & Scope Boundary Matrix

All 12 Phase A & Phase 3 documents align cleanly on **Revision 4**, **`Metric A <= 25`** (batching fix from `87` -> `23`), **`Metric B <= 45 (M=0) / <= 49 (M=2)`** (warm `2`, `4`, `7–8`, `20`, `24`), **Metric C** (`rows_read`/`rows_written` secondary index awareness), **`PHASE_A_SQLITE_PROTOTYPE_TEST.sql` (`9/9` PASS)**, and strict separation between `Verified`, `Designed`, and `Acceptance criteria defined — NOT YET EXECUTED`:

- `ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` (Revision 4)
- `PHASE_A_DESIGN_CORRECTION_REPORT.md` (Revision 4)
- `PHASE_A_REVISION_4_FINAL_CHANGELOG.md`
- `PHASE_A_REVISION_4_VALIDATION_REPORT.md` (this file)
- `PHASE_A_SQLITE_PROTOTYPE_TEST.sql`
- `PHASE_A_SQLITE_PROTOTYPE_TEST_REPORT.md`
- `PHASE_A_REVISION_3_FINAL_CHANGELOG.md` & `PHASE_A_REVISION_3_VALIDATION_REPORT.md` *(supersedence header pointers added)*
- `MASTER_PROMPT_V2_GAP_ALIGNMENT_AUDIT.md`
- `PHASE_3_API_CONTRACT.md`
- `PHASE_3_BACKEND_GAP_ANALYSIS.md`
- `PHASE_3_FLUTTER_IMPLEMENTATION_PLAN.md`
- `PHASE_3_REPOSITORY_INSPECTION.md`
- `/sdcard/Download/RelayNest_Current_Status_and_Handoff.md`

### Baseline Immutability Check *(Historical Rev 4 Pre-0004 Snapshot + Phase 0 Note)*
- **`backend/` tree (`67a99b8b...` historical; `857a37aa...` current `main` w/ `0001..0004`):** Zero Account Architecture implementation code or `0005_accounts.sql` exists yet (`backend/migrations/` contains only `0001_init.sql`, `0002_seed_defaults.sql`, `0003_circuit_window.sql`, and committed `0004_d1_write_budget.sql`).
- **`mobile/` tree (`8e9979af...` / code `3c012380...`):** Untouched (`Stage 5` has not begun).
- **`docs/00-master-spec.md` & `.github/`:** `00-master-spec.md` unchanged (`cd563628...`).

---

## 4. Explicit List of Phase B–H Acceptance Tests Still `NOT YET EXECUTED`

All items below remain **`Acceptance criteria defined — NOT YET EXECUTED`** until Phase A receives explicit owner approval and Phase B begins:
1. `0005_accounts.sql` migration upgrade on populated `0001..0004` database + ciphertexts + `PRAGMA foreign_key_check === 0` + `deleteWithChildren` (`Phase B`, renumbered from `0004_accounts.sql` in Phase 0).
2. `workerd` (`pnpm test:workers`) verification of `db.batch()` semantics, `UPDATE ... RETURNING`, `json()` conditional rollback idiom, and `meta.rows_written` / `meta.rows_read` (`Phase B–E`).
3. Concurrent half-open probe lease acquisition, crashed-Worker timeout recovery, stale-token fencing, and multi-account outage escalation excluding `401`/`429`/disabled/empty/`invalid` keys (`Phase C`).
4. 4-topology Account-first `round_robin`, `priority`, `LRU`, and `LOU` fairness tests (`Phase C`).
5. Multi-request Hono API concurrency tests (`PATCH /models/:id` vs `DELETE /accounts/:id`), 9-case connection-test matrix (`generic_http` non-mutating), and `/v1/models` configured-path + KV invalidation tests (`Phase C–D`).
6. Revised `rate-limit-and-budget.test.ts` asserting **Metric A (`<= 25` calls)** and **Metric B (`<= 45` `M=0` / `<= 49` `M=2`)**, mid-day usage attribution `SUM/GROUP BY`, and `legacy_unattributed` `NULL` handling (`Phase E`).
7. `BackupService` `v1`/`v2` export/import conflict pre-checks (`409`), insert-before-prune eligibility restore, and `credential_restore_supported: false` (`Phase F`).
8. Flutter `HAVENORA1/Tikala` Account UI & full Mobile + Backend CI (`Phase G–H`).

---

## 5. Final Phase A Revision 4 Verdict

**`READY FOR FINAL OWNER APPROVAL`**

*(Phase B–H remains strictly paused until the project owner explicitly approves Phase A Revision 4.)*
