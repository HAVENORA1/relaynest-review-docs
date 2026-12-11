# RelayNest — Phase A SQLite Prototype Test Report

- **Date:** 2026-12-11
- **Test Artifact:** `PHASE_A_SQLITE_PROTOTYPE_TEST.sql`
- **Scope:** Standalone `:memory:` structural verification of Revision 4 database constraints, SQLite triggers, and atomic batch rollback behavior (`0` production files or `backend/migrations/` modified). *(Phase 0 Note: Target migration renamed from `0004_accounts.sql` to `0005_accounts.sql`; schema under test unchanged.)*

---

## 1. Test Environment & Exact Commands Executed

| Environment | Exact Version Observed | Command Executed |
|---|---|---|
| **CLI Engine (`sqlite3`)** | **`3.44.5`** (`2025-07-24`, 64-bit) | `cd /data/user/0/ai.antigem/files/home/projects/relaynest && sqlite3 :memory: < PHASE_A_SQLITE_PROTOTYPE_TEST.sql 2>&1` *(Note: negative constraint assertions deliberately emit runtime constraint errors while `.mode` / `SELECT` rows confirm post-rollback state.)* |
| **Node Engine (`node:sqlite`)** | **`Node v26.13.1` / `SQLite 3.54.1`** | Programmatic `BEGIN IMMEDIATE ... COMMIT` / `catch { ROLLBACK }` harness mirroring `SqliteD1Database.batch()` (`backend/tests/helpers/d1-sqlite.ts:87-100`). |
| **Cloudflare `workerd` / Remote D1** | **NOT EXECUTED** (`android arm64` blocks local `workerd`) | Pending Phase B CI execution inside `backend/tests/workers/workerd-smoke.test.ts` on `ubuntu-latest`. |

---

## 2. Executed Test Cases, Expected vs Actual Results

| Case ID | Invariant Tested | Expected Result | Actual Observed Result (`sqlite3 3.44.5` & `node:sqlite 3.54.1`) | Status |
|---|---|---|---|---|
| **CASE 1 / N1** | Composite FK `(account_id, provider_id)` on `credentials` | Cross-provider insert `('p1', 'a3')` where `a3.provider_id = 'p2'` aborts with FK violation; `credentials` count stays `2`. | `sqlite3`: `Runtime error near line 131: FOREIGN KEY constraint failed (19)` -> `CASE_1_COMPOSITE_FK \| PASS \| cred_count=2`. `node:sqlite`: `{ ok: false, err: 'FOREIGN KEY constraint failed' }`. | **PASS** |
| **CASE 2 / N2** | Account deletion restriction (`ON DELETE RESTRICT`) | `DELETE FROM accounts WHERE id = 'a1'` while credential `c1` references `a1` fails FK check; `a1` & `c1` stay intact. | `sqlite3`: `Runtime error near line 140: FOREIGN KEY constraint failed (19)` -> `CASE_2_ACCOUNT_ON_DELETE_RESTRICT \| PASS`. `node:sqlite`: `{ ok: false, err: 'FOREIGN KEY constraint failed' }`. | **PASS** |
| **CASE 3 / N3** | Empty `selected_accounts` model INSERT blocked (`trg_models_selected_nonempty_ins`) | Inserting `'m_bad_empty'` directly with `'selected_accounts'` aborts; trigger-safe `all_accounts -> mae -> selected_accounts` batch commits cleanly. | `sqlite3`: `Runtime error near line 150: selected_accounts_empty_eligibility (19)` -> `CASE_3_EMPTY_SELECTED_INSERT_BLOCKED \| PASS`; atomic `m1` batch committed cleanly. `node:sqlite`: `N3 { ok: false, err: 'selected_accounts_empty_eligibility' }`, `N3a { ok: true }`. | **PASS** |
| **CASE 3B / N3b** | Switching `'all_accounts'` model to `'selected_accounts'` without `mae` rows (`trg_models_selected_nonempty_upd`) | `UPDATE models SET eligibility_mode = 'selected_accounts'` aborts and keeps `'all_accounts'`. | `sqlite3`: `Runtime error near line 163: selected_accounts_empty_eligibility (19)` -> `CASE_3B_EMPTY_SELECTED_UPDATE_BLOCKED \| PASS`. `node:sqlite`: `{ ok: false, err: 'selected_accounts_empty_eligibility' }`. | **PASS** |
| **CASE 4 / N4** | Cross-provider eligibility trigger (`trg_mae_same_provider_ins`) | Inserting `('m1', 'a3')` (`m1` on `p1`, `a3` on `p2`) aborts cleanly. | `sqlite3`: `Runtime error near line 171: mae_provider_mismatch (19)` -> `CASE_4_CROSS_PROVIDER_MAE_BLOCKED \| PASS`. `node:sqlite`: `{ ok: false, err: 'mae_provider_mismatch' }`. | **PASS** |
| **CASE 5 / N5** | Deleting last eligible Account + rollback of prior credential move (`trg_mae_no_empty_del`) | Batch executes Step 1 `UPDATE credentials c1 -> a2`, Step 2 `DELETE FROM accounts a1`; trigger aborts Step 2 and batch rollback restores `c1 -> a1`, `a1` intact, `mae` intact. | `sqlite3`: `Runtime error near line 183: selected_accounts_empty_eligibility (19)` + rollback -> `CASE_5_LAST_ELIGIBLE_DELETE_ROLLBACK \| PASS`. `node:sqlite`: `{ ok: false, err: 'selected_accounts_empty_eligibility' }`, `cred c1 acct: a1`. | **PASS** |
| **CASE 6 / N6** | Insert-before-prune eligibility update (`[a1] -> [a2]`) + reassign/delete `a1` | Inserting `a2` before pruning `a1` avoids intermediate `0`-row state; reassigning `c1 -> a2` & deleting `a1` commits cleanly preserving ciphertext `'v2.ciphertext.1'`. | `sqlite3`: `CASE_6_SAFE_SWAP_AND_REASSIGN_DELETE \| PASS`. `node:sqlite`: `{ ok: true }`, `cred c1 acct: a2`. | **PASS** |
| **CASE 7 / N7** | Sequential post-commit simulation of last-account guard (`confirm_last_account=false` batch assertion) *(single-connection `:memory:` rollback test; NOT actual parallel HTTP request concurrency)* | First verifies `DELETE FROM accounts a2` hits `trg_mae_no_empty_del` while `m1` is `selected_accounts`; then switches `m1` sequentially to `all_accounts` (simulating a pre-batch enabled-model state) and executes `BEGIN IMMEDIATE; DELETE c1; DELETE a2; SELECT ... json(...);` -> trailing `json()` check aborts and rolls back restoring `c1` & `a2`. | `sqlite3`: `Runtime error near line 220: selected_accounts_empty_eligibility (19)` + `Runtime error near line 232: malformed JSON` + `ROLLBACK` -> `CASE_7_LAST_ACCOUNT_BATCH_ROLLBACK \| PASS`. `node:sqlite`: `{ ok: false, err: 'malformed JSON' }`, `c1 still exists: 1`. | **PASS** *(Simulated sequential state)* |
| **CASE 8 / N8** | Trigger-safe `ProvidersRepository.deleteWithChildren` order + `PRAGMA foreign_key_check` | Deleting `p1` owning `selected_accounts` model `m_sel`, credential `c1`, and account `a2` in order `models -> credentials -> accounts -> providers` succeeds with `0` FK errors. | `sqlite3`: `CASE_8_PROVIDER_DELETE_ORDER_AND_FK_CHECK \| PASS`, `PRAGMA foreign_key_check` returned 0 rows. `node:sqlite`: `{ ok: true }`, `fk_check rows: 0`. | **PASS** |

---

## 3. Known Limitations of This Prototype Execution

1. **In-Memory Local Engines Only (`NOT VERIFIED` on Live Cloudflare D1):** Validated on local `sqlite3 3.44.5` and `node:sqlite 3.54.1`; execution inside `workerd` (`@cloudflare/vitest-pool-workers`) and remote Cloudflare D1 awaits Phase B Linux CI. In particular, the trailing `json('{last_account_on_active_provider')` conditional rollback trick for `confirm_last_account=false` relies on SQLite built-in `json()` error raising and must be verified explicitly in `workerd-smoke.test.ts` before Phase B merge.
2. **Sequential Transaction Ordering vs Real Concurrent HTTP Requests (`NOT EXECUTED`):** The `:memory:` suite validates single-connection SQL trigger and atomic `BEGIN IMMEDIATE` rollback behavior by setting up precondition states sequentially prior to each test transaction. It does **not** run parallel asynchronous HTTP requests (`PATCH /models/:id` vs `DELETE /accounts/:id`) across concurrent Worker isolates or real D1 `db.batch()` HTTP serialization; multi-request concurrency tests remain **`NOT EXECUTED` (`Acceptance criteria defined`)** for Phase D.
3. **Partial Schema Scope:** `PHASE_A_SQLITE_PROTOTYPE_TEST.sql` models the 5 invariant tables (`providers`, `accounts`, `credentials`, `models`, `model_account_eligibility`); full `0001..0005` migration tests (incorporating committed `0004_d1_write_budget.sql` plus planned `0005_accounts.sql` against `usage_*`, `quota_snapshots`, `routing_policies`, and encrypted ciphertexts) remain **`Acceptance criteria defined`** for Phase 2A (`Phase B`).
