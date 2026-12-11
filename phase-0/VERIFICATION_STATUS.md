# RelayNest — Persistent Verification Status

- **Last updated:** 2026-12-11T15:30:00+05:30 (Phase 0 Documentation Alignment)
- **Current Backend Baseline (`HAVENORA1/RelayNest` `main`):** `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca` *(CI Run [`48750851533`](https://github.com/HAVENORA1/RelayNest/actions/runs/48750851533): `pnpm typecheck` PASS, `48/48` Node, `4/4` `workerd`, `wrangler deploy --dry-run` PASS `576.90 KiB`; contains `0001`–`0004` incl. `0004_d1_write_budget.sql`. Historical Phase 2 freeze prior to D1 Guard: `67a99b8b81f90b216b7928f7f19e963e81f54e03`)*
- **Current Mobile Baseline (`HAVENORA1/Tikala` `main`):** docs `8e9979af99308d2d123fa9ed6cb1a96627a9fc31` / Flutter code `3c0123808dd15e8a34b7328fc5ee1b2db7e05930` *(Run [`48562247495`](https://github.com/HAVENORA1/Tikala/actions/runs/48562247495): `111/111`, `0` analyzer issues, `app-debug.apk` `16414630247`; Stages 5–7 **NOT STARTED**)*
- **Public Review Docs Baseline (`HAVENORA1/relaynest-review-docs` `main`):** `86a4f0dd41147dee5d9992a177e520d34d0db26f`
- **Account Architecture:** **Design only** (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` Rev 6 + Phase 0 Reconciliation); **`0005_accounts.sql` NOT CREATED**.
- **Production Environment:** **NOT PROVISIONED AND NOT DEPLOYED** (`backend/wrangler.toml` has `0000...` placeholder IDs; production deploy requires separate explicit owner approval).
- **Approved Historical Mobile Stage Checkpoints (`HAVENORA1/Tikala`):** Stage 0+1 `1fa4fe97397df1dd4da9c2d3493bda151d96b928` (`48487490655`, `27/27`) | Stage 2 `c6aeae9ea64a7c7d5ca514e2660095fd7185e53c` (`48491869863`, `43/43`) | Stage 3 `e21539cf1439709d7136cd37ceb21086e363e22e` (`48507848188`, `73/73`) | Stage 4 `3c0123808dd15e8a34b7328fc5ee1b2db7e05930` (`48562247495`, `111/111`).
- **Verified Source Identifiers (`Phase 0`):**
  - `docs/00-master-spec.md` SHA-256: `cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef` (immutable)
  - `mobile/` git tree OID: `4eeccf0285146010d69b93c4cfb77e38df0c72e5` (unchanged since `3c012380`)
  - Local `backend/scripts/verify-staging-d1-budget.ts`: untracked temporary local verification script only (removed from `HAVENORA1/RelayNest` before `857a37aa`)

---

## 1. Recorded Verification Ledger

> **Reuse Rule:** Checks marked **Source Changed After Check: `No`** with status **`PASS`** remain valid and are NOT needlessly re-executed unless relevant files change.

| Check Name | Exact Command | Result | Date | Relevant Commit / Hash | Source Changed After Check |
|---|---|---|---|---|---|
| Master spec & frozen docs integrity | `sha256sum docs/00-master-spec.md` & git tree check vs `67a99b8b...` | **PASS** (`cd563628...`, `docs:c7de5a27...`) | 2026-12-10 08:52Z | `67a99b8b...` / `e21539cf...` | **No** (reuse) |
| Backend tree integrity vs frozen commit | Temporary `git write-tree` on `backend` vs `HAVENORA1/RelayNest` `67a99b8b...` | **PASS** (`e323d7a4998cd6ce9aab633dbe720a0d23768c29`) | 2026-12-10 08:52Z | `67a99b8b...` | **No** (reuse) |
| Backend TypeScript & unit/integration suite (`857a37aa` CI `48750851533`) | `pnpm typecheck && pnpm test && pnpm test:workers && pnpm exec wrangler deploy --dry-run --outdir dist` | **PASS** (`0` TS errors, `9/9` files `48/48` Node, `1/1` `4/4` `workerd`, `576.90 KiB`) | 2026-12-11 | `HAVENORA1/RelayNest` `857a37aa...` | **No** *(Phase 0 touched docs only)* |
| Backend D1 Write Budget Staging Check *(pre-cleanup commit)* | `.github/workflows/staging-verify.yml` (`48744659575`) on `relaynest-staging` + `relaynest-db-staging` | **PASS** (`0004` applied, `42 == 42` writes, `503` hard stop, SSE heartbeats). *Note: post-cleanup `857a37aa` runtime delta `NOT VERIFIED` on staging; real providers `NOT VERIFIED`.* | 2026-12-11 | `3e516f7a` (`fix/d1-write-budget-guard`) | **Yes** (cleanup `d370a9b6` -> `cf410ff3` -> `857a37aa`) |
| Historical Phase 2 TypeScript/Node/Staging checks *(pre-D1-guard baseline)* | `cd backend && pnpm typecheck && pnpm test` / `staging-verify` | **PASS** (`36/36`, `workerd 3/3`, staging `48476748448`) | 2026-12-10 | `67a99b8b...` *(historical baseline)* | Superseded by `857a37aa` |
| Phase 0 master spec, runtime diff & Node test verification | `sha256sum docs/00-master-spec.md`, `diff -rq backend/ mobile/`, `pnpm typecheck`, `pnpm test`, `sqlite3 :memory: < PHASE_A_SQLITE_PROTOTYPE_TEST.sql` | **PASS** (`cd563628...`, `0` runtime/migration/mobile diffs vs upstream `857a37aa`/`8e9979af`, `0` TS errors, `9/9` files `48/48` Node tests in `9.68s`, `9/9` SQLite prototype cases PASS; local `workerd`/`flutter` unsupported on `android arm64`) | 2026-12-11 | `857a37aa` + Phase 0 docs | Docs only |
| Android security & secret scan *(Stage 4 Follow-Up)* | `allowBackup`, `cleartextTrafficPermitted`, secret scan across `mobile/lib`, `mobile/test`, `mobile/android` | **PASS** (`allowBackup="false"`, release cleartext `false`, debug loopback-only, `0` leaked secrets) | 2026-12-10 14:21Z | `3c012380...` / `mobile:4eeccf02...` | **No** |
| Flutter SDK version & deps *(Stage 4 Follow-Up CI `48562247495`)* | `cd mobile && flutter --version && flutter pub get` | **PASS** (`Flutter 3.50.2`, `Dart 3.14.2`, exit `0`) | 2026-12-10 14:00:00Z | `3c012380...` / `mobile:4eeccf02...` | **No** |
| Flutter static analyzer *(Stage 4 Follow-Up CI `48562247495`)* | `cd mobile && flutter analyze --fatal-infos` | **PASS** (`No issues found! (ran in 9.3s)`) | 2026-12-10 14:00:11Z | `3c012380...` / `mobile:4eeccf02...` | **No** |
| Flutter unit & widget tests *(Stage 4 Follow-Up CI `48562247495`)* | `cd mobile && flutter test` | **PASS** (`111 tests passed`, `18` files, `0` failed, `0` skipped) | 2026-12-10 14:01Z | `3c012380...` / `mobile:4eeccf02...` | **No** |
| Android debug APK build & upload *(Stage 4 Follow-Up CI `48562247495`)* | `cd mobile && flutter build apk --debug` + `upload-artifact` | **PASS** (`✓ Built build/app/outputs/flutter-apk/app-debug.apk`, artifact `16414630247` ZIP `88,095,603 bytes`) | 2026-12-10 14:03:22Z | `3c012380...` / `mobile:4eeccf02...` | **No** |
| Debug APK binary extract/SHA-256 check *(Artifact `16414630247`)* | Download `relaynest-mobile-debug-apk` (`16414630247`) via Azure CDN | **NOT VERIFIED locally** (Azure Blob CDN throttled / timed out `rc=28` at `310,242 / 88,095,603 bytes`; prior Stage 4 baseline `16406400480` on `e57c7ac5...` passed at `167,143,274 bytes`, `42e5cea3...`) | 2026-12-10 14:26Z | Artifact `16414630247` | N/A |
| Stage 4 Follow-Up manifest checksum verification | `sha256sum -c SHA256SUMS_STAGE_4.txt` | **PASS** | 2026-12-10 14:28Z | Stage 4 deliverables | **No** |
| Real Third-Party Providers, Physical Android Hardware (`FLAG_SECURE`/Keystore/Release Signing), Production CF | N/A | **NOT VERIFIED / NOT DEPLOYED** | 2026-12-11 | N/A | N/A |

---

## 2. Historical CI Run Trace (`HAVENORA1/Tikala`)
- **Stage 0–1:** `48486169153`, `48486600752` -> [`48487490655`](https://github.com/HAVENORA1/Tikala/actions/runs/48487490655) (`1fa4fe97...`, **PASS** `27/27`).
- **Stage 2:** `48490428165`, `48491125913` -> [`48491869863`](https://github.com/HAVENORA1/Tikala/actions/runs/48491869863) (`c6aeae9e...`, **PASS** `43/43`).
- **Stage 3:** `48495631497`, `48496122293`, `48496756862`, `48497382816`, `48498102612` -> [`48498830294`](https://github.com/HAVENORA1/Tikala/actions/runs/48498830294) (`5cfe54f95cb58cec05d486f496ad947a62ec981d`, **PASS** `67/67`), `48501708122` -> [`48502787383`](https://github.com/HAVENORA1/Tikala/actions/runs/48502787383) (`388331bd...`, **PASS** `70/70`), `48506893627` -> [`48507848188`](https://github.com/HAVENORA1/Tikala/actions/runs/48507848188) (`e21539cf...`, **PASS** `73/73`).
- **Stage 4 (Provider & Credential Management):** `48540366454`, `48541284459`, `48542827854`, `48544066332`, `48545162007` -> [`48546349529`](https://github.com/HAVENORA1/Tikala/actions/runs/48546349529) (`e57c7ac5...`, **PASS** `107/107` + `16406400480`).
- **Stage 4 Final Safety Follow-Up:** `48560696489` (`c17d2595...`, `109/111`, caught `ConnectionTestResultDialog` `Wrap` overflow) -> [`48562247495`](https://github.com/HAVENORA1/Tikala/actions/runs/48562247495) (`3c0123808dd15e8a34b7328fc5ee1b2db7e05930`, **PASS** `111/111` + `app-debug.apk` `16414630247`).
