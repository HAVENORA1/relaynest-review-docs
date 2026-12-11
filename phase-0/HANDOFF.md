# RelayNest — Handoff

- **Date:** 2026-12-11 *(Updated in Phase 0; original Phase 1 Antigravity migration handoff: 2026-12-09)*
- **Current Phase:** **Phase 0 Completed — Awaiting Owner Approval for Phase 1B (Backend Correctness Fixes)**
- **Local Workspace:** `/data/user/0/ai.antigem/files/home/projects/relaynest` *(remote `private -> HAVENORA1/Tikala.git`, base commit `26c1a137` + uncommitted working tree overlay)*
- **Dual-Repository Baselines (Owner-Approved Split):**
  - **Backend (`HAVENORA1/RelayNest`, `main`):** `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca` (`0001_init.sql`–`0004_d1_write_budget.sql`; CI Run `48750851533` PASS: `typecheck`, `48/48` Node, `4/4` `workerd`, `wrangler deploy --dry-run` `576.90 KiB`)
  - **Mobile (`HAVENORA1/Tikala`, `main`, private):** docs `8e9979af99308d2d123fa9ed6cb1a96627a9fc31` / Flutter code `3c0123808dd15e8a34b7328fc5ee1b2db7e05930` (CI Run `48562247495` PASS: `111/111`, `0` analyzer issues, `app-debug.apk` built)
  - **Audit Docs Repo (`HAVENORA1/relaynest-review-docs`, `main`, public):** `86a4f0dd41147dee5d9992a177e520d34d0db26f`
- **Account Architecture:** **Design only** (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md` Rev 6 + Phase 0 Reconciliation); future migration **`0005_accounts.sql` — NOT CREATED**.
- **Flutter Stages 5–7:** **NOT STARTED** *(queued in Phase 3 after Phase 1B & Phase 2A per owner decision)*.
- **Production Environment:** **NOT PROVISIONED AND NOT DEPLOYED** *(requires separate verification & explicit owner approval)*.
- **Master Spec Checksum (`docs/00-master-spec.md`):** `cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef` (immutable).

---

## 1. Read in this order

1. **`PHASE_0_COMPLETION_REPORT.md`** — repository synchronization mapping, local artifact classification, `0005_accounts.sql` renumber, D1 write-budget reconciliation, and API contract findings.
2. **`docs/audit/RELAYNEST_MASTER_PROGRESS.md`** & **`PROGRESS.md`** — authoritative status distinguishing **Implemented**, **Tested**, **Integration verified**, **Staging verified**, and **Production deployed**.
3. **`VERIFICATION_STATUS.md`** — exact CI / staging / local command ledger and remaining unverified runtime items.
4. **`docs/00-master-spec.md`** — owner's original specification, verbatim and immutable (`cd563628...`).
5. **`docs/03-api-contract.md`** (incl. §7.4) & **`docs/09-risks-decisions.md`** — confirmed live `admin/v1` shapes and design decisions D1–D16.
6. **`docs/audit/RELAYNEST_NEXT_IMPLEMENTATION_PLAN.md`** — locked Phase 0 -> Phase 1B -> Phase 2A -> Phase 3 -> Phase 4 -> Phase 5 roadmap.

---

## 2. One-paragraph summary

RelayNest is a Cloudflare Workers/D1 AI API gateway that exposes one OpenAI-compatible base URL and RelayNest-issued `rn_...` keys, routing across free-tier OpenRouter, Groq, Gemini, and Cerebras behind explicit capability-checked fallback groups. A Flutter Android app manages configuration and monitoring only — it has no chat UI. Phase 1 produced the architecture, schema, API contract, security model, routing/fallback rules, monitoring truth model, test matrix, and risk/decision register. An independent review accepted the architecture and mandatory key system, then found four correctness issues and a timeout ambiguity. All five were corrected in the Markdown docs without writing code. The owner has not yet approved Phase 1.

---

## 3. What is complete

- 11 design documents: `docs/00-master-spec.md` through `docs/10-roadmap.md`.
- `README.md` — project overview and index.
- `PROGRESS.md` — phase status, confirmed requirements, correction report, decisions D1–D16, environment facts, handoff protocol, changelog.
- Review and consistency corrections applied (details in `PROGRESS.md` §4):
  1. **Rate limiting/accounting:** atomic D1 fixed-window limiter with `expires_at` (preserving `gw_daily:`); one slot per authenticated gateway request; zero-D1-write pre-auth admin IP limiting (`D16` Option A: optional Edge WAF unverified + bounded per-isolate memory map, **not** global DDoS protection, + post-auth `admin:global` in D1); `gateway_requests` separate from `usage_events`; tests designed.
  2. **D1 write budget:** recalculated across `N = 0..5` (default `N = 3`: ~15–17 writes, ~19–21 steady-state; schema-max `N = 5`: ~23–26 writes, ~29–32 steady-state); assumptions vs estimates vs unverified Cloudflare limits separated; `usage_daily` indefinite retention long-term D1 growth noted; paid upgrades disabled.
  3. **Fallback compatibility & KV invalidation:** explicit `fallback_groups` with unique `public_id`; `ux_models_group_provider_upstream` allowing shared + pinned group membership without cross-group fallback; adapter∩model capability checks before `free_only`; `auto` deduplication; KV `models:public:v1` invalidated across provider/model/group/routing/backup writes.
  4. **Monitoring accuracy & retention:** persistent `local_d1_observed` vs temporary `local_memory_observed`; `source`/`status`/`coverage`/`observed_at` preserved; `UNAVAILABLE`/`STALE` instead of zero; `hosting_metrics` 30d retention keeping latest snapshot; never official Cloudflare usage.
  5. **Timeouts & API contract:** unified timeout policy pending owner approval (`60 s` default / `120 s` provisional ceiling non-streaming overall; `60 s` default / `1–120 s` per-provider attempt; `30 s` default / `5–120 s` stream idle; `10 min` default & provisional ceiling stream max; Cloudflare platform caps unverified until Phase 2); `max_tokens`/`max_completion_tokens` conflict, `stream_options.include_usage`, min-budget exhaustion precedence, and missing `CF-Connecting-IP` clarified.
- Schema SQL block applied cleanly to local SQLite for syntax/schema validation: **16 tables**. This is not D1 verification.
- Master spec checksum verified:
  `cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef`
  (matches the uploaded original; do not modify either copy).
- Phase 1 documentation review ZIP created earlier:
  `RelayNest_Phase1_Documentation_Review.zip` (73,171 bytes, 13 files, byte-identical copies; it predates the corrections and is not the migration package).
- Migration package prepared with handoff docs, manifest, and checksums (verify with `MIGRATION_GUIDE.md`).

---

## 4. Correction report (concise)

The independent review blocked approval on these points. The design now answers them as follows:

| Issue | Correction now in the docs |
|---|---|
| **1. Rate limiting counted attempts, not requests; pre-auth admin D1 DoS risk** | One atomic `rate_limit_windows` UPSERT with `expires_at` per accepted gateway request (`gw:<client_id>`, optional `gw_daily:` preserved across 600 s minute grace cleanup). Retries/fallbacks never re-acquire. Pre-auth `/admin/v1/*` uses 0 D1 writes (optional Edge WAF unverified + bounded per-isolate memory IP limiter, **not** global DDoS/invocation-exhaustion protection, + in-memory 256-bit `rna_` verify); post-auth `admin:global` uses D1. Fail closed (`503`) if D1 limiter unavailable. Tests cover concurrency, `gw_daily:`, missing `CF-Connecting-IP`, and 0-D1-write pre-auth (`docs/08-testing.md` §3.10). |
| **2. D1 write budget was too optimistic** | Recalculated across `N = 0..5`: default `N = 3` is ~15–17 writes (~19–21 steady-state); schema-max `N = 5` is ~23–26 writes (~29–32 steady-state). Capacity separates assumptions, estimates (~5k–16k/day realistic at `N = 3`; ~3.0k–4.1k/day at `N = 5`), and unverified Cloudflare limits (illustrative 100k, 5% reserve). `usage_daily` kept forever (`D4`) with long-term D1 storage growth noted; `hosting_metrics` 30d retention added. Paid upgrades remain disabled. |
| **3. Fallback pools based on same `public_id` / SQL `cost_class` filter** | Gateway ids are explicit `fallback_groups.public_id`; `ux_models_group_provider_upstream` allows shared + pinned groups independently without cross-group fallback; `auto` deduplicates `(provider_id, upstream_model_id, credential_id)`. Candidate SQL returns all enabled members so `adapter ∩ model` capability checks (`400`) run before `free_only` (`503`). KV `models:public:v1` invalidates on provider, model, group, routing (`free_only`), and backup writes. |
| **4. Local counters were presented as reliable/account-wide** | Persistent local metrics are `local_d1_observed` from committed D1 rows; they survive restarts but can be incomplete. In-memory counters are `local_memory_observed`, per-isolate, `TEMPORARY`, never aggregated. Missing/stale data is `UNAVAILABLE`/`STALE`, never `0`. `hosting_metrics` retained 30d (latest kept). Local metrics are never official Cloudflare usage and never trigger “0%” alerts. `source`, `status`, `coverage`, `observed_at` are preserved end to end. |
| **5. Timeout interaction and API edge cases were ambiguous** | Unified policy pending owner approval (`D5`, `D15`): `60 s` default (`5–120 s` range, `120 s` ceiling) non-streaming overall; `60 s` default (`1–120 s`) per-attempt; effective = `min(provider, remaining)`; `2 s` min budget; `remaining <= 0` → `504`, low-budget after upstream failure → last normalized error; streaming clears both pre-stream timers (`30 s` idle, `10 min` default/ceiling max stream); Cloudflare platform caps unverified until Phase 2. |

**Implemented?** No. These are design corrections only. All claims about enforcement, concurrency, D1 write counts, `RETURNING`, and platform limits remain **unverified until Phase 2 tests pass**.

---

## 5. What is implemented vs NOT done (Phase 0 Reality)

- **Implemented & CI-tested (Unit / Integration / `workerd` / Mocked Flutter):**
  - `HAVENORA1/RelayNest` (`857a37aa`): Worker backend, Hono `/v1/*` + `/admin/v1/*`, `0001`–`0004` (`0004_d1_write_budget.sql`), AES-256-GCM credentials, SSRF guards, rate limiters, D1 daily write budget guard. *(Staging verified at `3e516f7a` / `48744659575`; `857a37aa` post-cleanup delta not re-verified on staging.)*
  - `HAVENORA1/Tikala` (`3c012380` / docs `8e9979af`): Flutter Android Stages 0–4 (`Connect`, `Dashboard`, `API Keys` w/ `FLAG_SECURE`, `Providers`/`Credentials` w/ mocked tests & debug APK).
- **Design Only / Not Done:**
  - **Account Architecture (`0005_accounts.sql`):** Design only (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`) — `0005_accounts.sql` NOT CREATED.
  - **Flutter Stages 5–7 & Release Signing:** NOT STARTED (`mobile/android/app/build.gradle.kts` unsigned).
  - **Real Third-Party Providers / Live CF Analytics / Physical Device Hardware Tests:** NOT VERIFIED (mocked CI only so far).
  - **Production Cloudflare (`relaynest` / `relaynest-db`):** NOT PROVISIONED AND NOT DEPLOYED (`0000...` placeholders in `backend/wrangler.toml`).

---

## 6. Valid Next Actions (Phase-Gated)

**Locked Execution Sequence:** `Phase 0 (complete)` -> **`Phase 1B (backend fixes)`** -> **`Phase 2A (Account Architecture 0005_accounts.sql)`** -> **`Phase 3 (Flutter Stages 5–7)`** -> **`Phase 4 (Staging + Real Providers + Release Signing + Physical Device E2E)`** -> **`Phase 5 (Production Provisioning & Deploy)`**.

1. Show final Phase 0 diff and wait for owner confirmation before committing/pushing docs to `HAVENORA1/RelayNest`, `HAVENORA1/Tikala`, or `HAVENORA1/relaynest-review-docs`.
2. Obtain explicit owner approval before starting **Phase 1B — Targeted Backend Correctness Fixes**.
3. Never deploy to production or modify `docs/00-master-spec.md` without separate explicit written owner approval.

---

## 7. Non-negotiable rules for the next agent

1. **Never modify** `docs/00-master-spec.md` (`cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef`).
2. **Never confuse unit/CI mocks with staging or production verification** — keep Implemented / Tested / Integration verified / Staging verified / Production deployed distinct.
3. **No chat UI** in the Android app — management/control panel only.
4. **No paid upgrade**, paid binding, or paid resource without explicit owner approval. Free-only is ON by default.
5. **One unified base URL** and **RelayNest `rn_...` keys**; provider keys never reach clients or the app.
6. **No secrets** in git, docs, logs, errors, screenshots, or ZIPs. Do not create `.env` or commit credentials.
7. **No fabricated data**: metrics carry source/status/coverage/observed_at; unknown is `UNAVAILABLE`, stale is `STALE`, never zero.
8. **Fallback only within explicit groups**, with adapter∩model capability checks; never silently drop parameters or switch models.
9. **One rate-limit slot per gateway request**, atomic and fail-closed; admin limits are separate.
10. **Keep separate dual repositories** (`HAVENORA1/RelayNest` backend, `HAVENORA1/Tikala` mobile) and never delete local workspace work without approval.

---

## 8. Verification evidence

| Check | Result |
|---|---|
| Master spec SHA-256 | `cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef` — matches original |
| Design docs count | 11 (`docs/00`–`docs/10`) |
| Schema check | SQL block applies cleanly to local SQLite; 16 tables; no foreign-key violations in the empty schema |
| Review ZIP | `RelayNest_Phase1_Documentation_Review.zip` — 73,171 bytes; 13 files; byte-identical to pre-correction docs; untracked |
| Migration package | `RelayNest_Antigravity_Migration.zip` — verify with `MIGRATION_GUIDE.md` §2; SHA-256 sidecar and delivery report |
| Implementation code | None (by design) |
| Phase 1 approval | Not given |
| Secrets scan | No real keys/tokens in the packaged files; placeholders only |

---

## 9. Known limitations and open questions

1. Fixed-window limiter permits a ~2× burst across a 60 s boundary.
2. Rate-limited rejections are not in D1; only Worker logs/analytics.
3. Local metrics can be incomplete after a crash or D1 write failure.
4. Capability declarations are owner-maintained; behavioral identity cannot be proven by RelayNest.
5. Current Cloudflare execution limits, Edge WAF free-tier availability, Workers `ratelimit` binding compatibility, D1 delete billing, UPSERT `RETURNING`, and blocked-UPSERT write accounting are unverified Phase 2/3 checks.
6. Pre-auth `/admin/v1/*` performs 0 D1 writes, but a per-isolate in-memory IP limiter is NOT global DDoS protection and does not prevent distributed Worker invocation exhaustion across PoPs/isolates.
7. No implementation tests have run; the matrix is design-only.
8. Free-plan capacity is a real constraint; worst-case 5-attempt fallback (~23–26 / ~29–32 writes) reduces D1 daily capacity proportionally, and indefinite `usage_daily` retention (`D4`) causes long-term monotonic storage growth.
9. The package excludes the source environment's `.git` directory and the pre-correction review artifacts; the live project retains them. See `FILE_MANIFEST.md`.
10. The owner has not chosen final values for every editable setting (including timeouts in `D5`/`D15`, uniqueness `D2`, and pre-auth policy `D16`); defaults in the docs are recommendations, not approvals.

---

## 10. Document map

| File | Use |
|---|---|
| `README.md` | Short overview and index |
| `PROGRESS.md` | Authoritative status, requirements, correction report, decisions, next steps |
| `PROJECT_CONTEXT.md` | Full context, architecture, invariants, glossary |
| `HANDOFF.md` | This file; immediate state and next actions |
| `MIGRATION_GUIDE.md` | Import/verify the package in Antigravity |
| `NEXT_AGENT_PROMPT.md` | Copy-paste prompt for the next agent |
| `FILE_MANIFEST.md` | Package contents, sizes, checksums, exclusions |
| `docs/00-master-spec.md` | Owner spec, verbatim, immutable |
| `docs/01-architecture.md` | System/backend/Android architecture, flows, layout |
| `docs/02-database.md` | D1 schema, migrations plan, retention, limiter, write budget |
| `docs/03-api-contract.md` | Gateway/admin API, key lifecycle, errors, limits, timeouts |
| `docs/04-adapters.md` | Adapter interface, provider mappings, capability model |
| `docs/05-security.md` | Threat model, auth, encryption, SSRF, redaction, rate limits |
| `docs/06-routing.md` | Fallback groups, eligibility, strategies, cooldown, circuit, timeouts |
| `docs/07-monitoring.md` | Usage/quota truth model, hosting metrics, alerts |
| `docs/08-testing.md` | Test matrix, including limiter/accounting/write-budget/timeout tests |
| `docs/09-risks-decisions.md` | Risks, limitations, D1–D16, phase-gate rule |
| `docs/10-roadmap.md` | Three-phase build plan and gates |
