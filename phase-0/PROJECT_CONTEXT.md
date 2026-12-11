# RelayNest — Project Context

- **Purpose:** self-contained architectural and operational context for developers and reviewers.
- **Snapshot date:** 2026-12-11 *(Phase 0 Documentation Alignment; original Phase 1 snapshot 2026-12-09)*
- **Current phase:** **Phase 0 Complete — Dual-Repository Sync & `0005_accounts.sql` Renumbering** *(Awaiting Phase 1B approval)*
- **Gate status:** **Production NOT PROVISIONED and NOT DEPLOYED.** Runtime changes require phase-gate approval (`Phase 1B` next).
- **Implementation state:**
  - **Backend (`HAVENORA1/RelayNest` `main` `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca`):** Implemented through Phase 2 + D1 Write Budget Guard (`0001_init.sql`–`0004_d1_write_budget.sql`), passing CI Run `48750851533` (`typecheck`, `48/48` Node, `4/4` `workerd`, `wrangler deploy --dry-run`; staging verified earlier at `3e516f7a`).
  - **Mobile (`HAVENORA1/Tikala` `main` `8e9979af99308d2d123fa9ed6cb1a96627a9fc31`, code `3c0123808dd15e8a34b7328fc5ee1b2db7e05930`):** Flutter Android Stages 0–4 implemented & passing CI (`48562247495`: `111/111`, `0` analyzer issues, debug APK built; physical device unverified). **Stages 5–7 NOT STARTED.**
  - **Account Architecture (`0005_accounts.sql`):** **Design only** (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`) — migration `0005_accounts.sql` **NOT CREATED**.
- **Authoritative status files:** `PROGRESS.md`, `VERIFICATION_STATUS.md`, `PHASE_0_COMPLETION_REPORT.md`, and `docs/audit/RELAYNEST_MASTER_PROGRESS.md`.

---

## 1. What RelayNest is

RelayNest is a single-owner AI API gateway plus a Flutter Android **management app**:

1. It exposes **one stable OpenAI-compatible base URL**:
   `https://<worker>.<subdomain>.workers.dev/v1`
2. External clients authenticate with **RelayNest-issued keys** (`rn_...`), never with provider keys.
3. The Cloudflare Worker routes requests across configured free-tier providers (initially OpenRouter, Groq, Google Gemini, Cerebras, plus custom OpenAI-compatible providers).
4. The Android app is a control panel: providers, credentials, fallback groups, models, routing, API keys, usage, hosting metrics, alerts, settings, and backup/restore.
5. The app has **no chat UI, no prompt composer, and no chat history**. This is a confirmed owner requirement and a hard scope constraint.

The project executes in owner-gated phases across dual repositories (`HAVENORA1/RelayNest` + `HAVENORA1/Tikala`):

| Phase | Scope | Status |
|---|---|---|
| Phase 1 | Architecture, schema, API contract, security, routing, monitoring, tests design | Approved (`2026-12-09`, `D1–D16`) |
| Phase 2 + D1 Guard | Cloudflare Workers backend (`0001`–`0004`), automated CI & staging base (`857a37aa`) | Implemented & CI verified (`48750851533`); staging delta `NOT VERIFIED`; prod NOT DEPLOYED |
| Phase 3 (Stages 0–4) | Flutter Android Scaffold, Auth, Dashboard, Keys, Providers/Creds (`3c012380` / `8e9979af`) | Implemented & mocked CI verified (`48562247495`); physical device `NOT VERIFIED` |
| Phase 0 | Dual-repo sync verification, docs alignment, `0005_accounts.sql` renumber | Complete (`2026-12-11`, awaiting commit confirmation) |
| Phase 1B | Targeted backend correctness fixes & admin API readiness | Pending owner approval |
| Phase 2A | Account Architecture (`0005_accounts.sql`, Phases B–H) | Design only (`0005_accounts.sql` NOT CREATED) |
| Phase 3 (Stages 5–7) | Flutter Groups/Models/Routing, Usage/Hosting/Alerts/Audit, Settings/Backup/Diagnostics | NOT STARTED |
| Phase 4 | Staging w/ real providers, Android release signing, physical-device E2E | NOT STARTED |
| Phase 5 | Production Cloudflare provisioning & deployment | **NOT PROVISIONED / NOT DEPLOYED** (separate gate) |

---

## 2. Owner-confirmed requirements (non-negotiable)

Confirmed 2026-12-09..2026-12-11:

1. **Management-only Android app.** No AI chat UI, no prompt composer, no conversation history.
2. **Cloudflare Free plan + `*.workers.dev`** to start. No paid upgrade, paid binding, or paid resource may be enabled without explicit owner approval.
3. **Owner Repositories (Dual-Repo Architecture Kept):** Backend lives in **`HAVENORA1/RelayNest`** (public), Flutter Android app lives in **`HAVENORA1/Tikala`** (private), and external review docs live in **`HAVENORA1/relaynest-review-docs`** (public, docs-only). Release APK signing keystore remains unprovisioned in git until Phase 4.
4. **Initial providers:** OpenRouter, Groq, Google Gemini, Cerebras (free tiers), plus `generic_http`.
5. **Mandatory unified access:**
   - One base URL for clients.
   - RelayNest-generated `rn_...` keys with create, list, revoke, and rotate; plaintext shown exactly once.
   - Provider keys remain encrypted on the backend and are never returned to clients or the app.
   - V1 endpoints: `POST /v1/chat/completions`, `GET /v1/models`, `GET /health`, `GET /v1/health`.
6. **Honest data only.** Every metric carries its source, status, coverage, and observation time. Unknown/stale data is shown as `UNAVAILABLE`/`STALE`, never as zero or a fabricated quota.
7. **No automatic paid fallback.** Free-only is ON by default and cannot be changed silently.
8. **Execution order locked in Phase 0:** `Phase 0 -> Phase 1B -> Phase 2A (Account Architecture 0005_accounts.sql) -> Phase 3 (Flutter Stages 5–7) -> Phase 4 -> Phase 5`.

Additional accepted architecture decisions: see §7 and `docs/09-risks-decisions.md` §3.

---

## 3. Current Phase Gate and Reality Check

- Phase 1 (`D1–D16`) was approved on `2026-12-09`. Phase 2 backend (`67a99b8b`, extended with `0004_d1_write_budget.sql` in `857a37aa`) and Mobile Stages 0–4 (`3c012380` / `8e9979af`) exist and pass automated CI.
- **No implementation code is being added in Phase 0**, and **no `0005_accounts.sql` migration exists yet**.
- Work still **NOT VERIFIED / NOT DONE**: real OpenRouter/Groq/Gemini/Cerebras calls, live CF GraphQL Analytics, physical Android `FLAG_SECURE`/Keystore/clipboard verification, Android release keystore signing, and all Production Cloudflare provisioning/deployment.
- Any runtime change (Phase 1B, Phase 2A, Phase 3) or production deploy (Phase 5) requires explicit owner approval.

---

## 4. Architecture at a glance

```
External OpenAI-compatible client
  │  Authorization: Bearer rn_...
  ▼
Cloudflare Worker  (TypeScript, Hono, Zod)
  ├─ /v1/chat/completions   gateway (auth → limiter → validation → routing → adapter fetch)
  ├─ /v1/models             cached public model/group list
  ├─ /health, /v1/health    liveness/readiness
  └─ /admin/v1/*            owner API (rna_ admin token)
        │
        ├─ D1 (SQLite): providers, credentials (encrypted), fallback groups, models,
        │   routing policies, gateway keys (hashed), request ledger, attempt ledger,
        │   atomic rate-limit windows, usage, quotas, alerts, audit, settings
        ├─ KV: `/v1/models` cache only (never counters or security decisions)
        └─ Provider APIs: OpenRouter, Groq, Gemini, Cerebras, custom OpenAI-compatible

Flutter Android management app
  └─ talks only to /admin/v1 with the owner admin token; no provider keys, no chat UI
```

**Stack:** Cloudflare Workers, D1 (`0001`–`0004`, 18 tables), KV, TypeScript, Hono, Zod, Vitest + `@cloudflare/vitest-pool-workers` (Backend); Flutter/Dart Material 3 (Android Mobile).
**Deployment target:** Free plan, `*.workers.dev` *(Staging `relaynest-staging` provisioned; Production `relaynest` NOT PROVISIONED / NOT DEPLOYED)*.
**Prefixes:** `/v1` gateway, `/admin/v1` admin, `/health` and `/v1/health` health.
**Repository topology:** Dual GitHub repos — `HAVENORA1/RelayNest` (`backend/` + `docs/`), `HAVENORA1/Tikala` (`mobile/` + `docs/`), plus `HAVENORA1/relaynest-review-docs` (public docs-only audit mirror).

---

## 5. Key flows

### 5.1 Gateway request

1. Assign `X-Request-Id` (`req_<uuid>`).
2. Authenticate `rn_...` key by SHA-256 hash lookup in `gateway_clients`; reject missing/unknown/revoked/disabled keys with `401 invalid_api_key` before any limiter count.
3. Acquire **one** atomic rate-limit slot for the key (`rate_limit_windows`, scope `gw:<client_id>`) after authentication and before body-size/schema validation.
4. Enforce body size (default 2 MiB), then validate the OpenAI-compatible request with Zod.
5. Resolve the requested `model` to an explicit fallback group (`fallback_groups.public_id`) or `auto`.
6. Build the eligible candidate list: group membership, adapter∩model capabilities (`400`), free-only policy (`503 free_only`), health/cooldown/circuit (`503`), timeout budget.
7. Select by policy (`priority`, `round_robin`, `least_recently_used`, `least_observed_usage`) and execute at most 3 attempts by default (schema max 5), only within the same group.
8. Write **one** `gateway_requests` row per accepted request and **one** `usage_events` row per provider attempt.
9. Return normalized response/error with `X-Request-Id` and, where safe, `X-RelayNest-Provider` / `X-RelayNest-Upstream-Model`.

Rate-limited rejections do **not** increment the window and do **not** create a ledger row; they are visible only in Worker logs/analytics. If the limiter store is unavailable, the gateway fails closed with `503 service_unavailable`.

### 5.2 RelayNest key lifecycle

- Create: generate `rn_` + 32 cryptographically random bytes (base64url); store only SHA-256 hash, prefix/last4, label, flags, timestamps; return plaintext once.
- List: masked only.
- Revoke: immediate; revoked keys fail before the limiter.
- Rotate: revoke old, create new, reveal new plaintext once.
- External client config: base URL `https://<worker>.<subdomain>.workers.dev/v1`, API key `rn_...`.

### 5.3 Admin access

- Owner admin token format `rna_...`; only its SHA-256 hash is stored in a Worker secret (`OWNER_ADMIN_TOKEN_HASH`).
- Android app stores the token in `flutter_secure_storage`; `allowBackup=false`.
- Admin rate limits are separate from gateway quotas and never burn D1 writes pre-auth:
  - optional Edge WAF rule on `/admin/v1/*` (Phase 3; availability/quotas on Free unverified)
  - Worker pre-auth per-IP: 300/min (`admin_ip:<ip>` in bounded per-isolate memory; `30/min` on `admin_ip:unknown` in prod when `CF-Connecting-IP` is absent; **0 D1 writes**; **not** global DDoS or invocation-exhaustion protection)
  - post-auth global: 120/min (`admin:global` atomic D1)
- Admin writes are audited with safe metadata only (never secrets or raw request bodies).

---

## 6. Data model summary *(Current `0001..0004` = `18` tables; `0005_accounts.sql` = Design Only)*

- **`0001_init.sql`–`0003_circuit_window.sql` (`16` tables):** `providers` (incl. `last_failure_at`), `credentials`, `fallback_groups`, `models`, `routing_policies`, `settings`, `gateway_clients`, `gateway_requests`, `rate_limit_windows`, `usage_events`, `usage_daily`, `quota_snapshots`, `hosting_metrics`, `alert_events`, `audit_events`, `rotation_state`.
- **`0004_d1_write_budget.sql` (`2` tables):** `d1_write_budget_daily`, `d1_write_reservations` (+ `idx_d1_write_reservations_recover`).
- **`0005_accounts.sql` (Design Only — NOT CREATED):** `accounts`, `model_account_eligibility`, `credentials` FK rebuild, `usage_events`/`usage_daily`/`quota_snapshots` account attribution (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`).

Key relationships and rules:

- A `models` row is a provider-specific member of one `fallback_groups` row; `ux_models_group_provider_upstream` allows the same `(provider_id, upstream_model_id)` in separate groups (e.g. shared pool + dedicated pinned group), while fallback is strictly intra-group.
- `fallback_groups.public_id` is the unique gateway-facing model id. Matching upstream model names/ids never creates a fallback pool.
- `gateway_requests` = one row per accepted client request; `usage_events` = one row per provider attempt.
- `rate_limit_windows` uses `(scope, window_start)` with `expires_at` (`window_end + 600 s grace`) and an atomic UPSERT; active `gw_daily:` windows are preserved across minute cleanup.
- Usage history is not foreign-keyed to providers/credentials so it survives deletions.
- Provider credentials are AES-256-GCM encrypted (`encrypted_secret`) with versioned keys; plaintext never leaves the Worker.

---

## 7. Critical decisions D1–D16 *(Approved `2026-12-09`)* & Phase 0 Architectural Decisions *(Approved `2026-12-11`)*

Full rationale: `docs/09-risks-decisions.md` §3.

| # | Decision | Summary |
|---|---|---|
| D1 | Admin auth | `rna_` high-entropy bearer token; SHA-256 hash in Worker secret; token in Android Keystore |
| D2 | Model naming/fallback *(pending)* | Explicit fallback groups (`public_id`); `ux_models_group_provider_upstream` allows shared + pinned groups; `auto` deduplication; no name-based fallback |
| D3 | Streaming | Non-streaming first; streaming enabled per adapter/model only after tests; clear error otherwise |
| D4 | Retention *(growth noted)* | Requests/usage events 90 d, `hosting_metrics` 30 d (keep latest), audit 180 d, alerts 90 d, `rate_limit_windows` via `expires_at`, `usage_daily` kept forever (long-term D1 storage growth noted) |
| D5 | Defaults *(pending)* | Free-only ON, priority routing, 3 attempts (schema max 5), `60 s` default / `5–120 s` overall, `60 s` default / `1–120 s` per-attempt, `30 s` default / `5–120 s` stream idle, `10 min` default / `1–10 min` stream max, 60 req/min gateway, 120/min admin D1 + 300/min per-isolate IP (`30/min` missing-IP prod), 2 MiB body |
| D6 | Metrics | Optional Cloudflare Analytics; local D1-observed metrics labelled with coverage/time; in-memory counters TEMPORARY; unavailable/stale never zero; plan limits unverified |
| D7 | V1 API | Text chat completions + models + health; unsupported fields & conflicting `max_tokens`/`max_completion_tokens` rejected explicitly |
| D8 | Deployment | `*.workers.dev` now; custom domain later |
| D9 | GitHub | Local git now; dedicated GitHub account/private repo/Actions in Phase 3; never assume HAVENORA1 |
| D10 | APK signing | Release keystore in Phase 3; GitHub encrypted secrets; documented offline backup |
| D11 | Device token storage | `flutter_secure_storage`; `allowBackup=false` |
| D12 | Rate limiting | Atomic D1 fixed-window UPSERT with `expires_at` per key (`gw:`, optional `gw_daily:`, post-auth `admin:global`); fail closed (`503`) |
| D13 | Accounting | One `gateway_requests` row per accepted request + one `usage_events` row per attempt; rate-limited rejections not in D1 |
| D14 | D1 write budget | Recalculated across `N = 0..5`: default `N = 3` (~15–17 / ~19–21 steady) and schema-max `N = 5` (~23–26 / ~29–32 steady); assumptions vs estimates vs unverified limits; 5% reserve; no auto paid upgrade |
| D15 | Timeouts *(pending)* | Non-streaming `60 s` default / `120 s` ceiling overall; `60 s` default / `1–120 s` per-attempt; `remaining <= 0` → `504`, low-budget after failure → last normalized error; streaming `30 s` idle / `10 min` max; platform caps unverified until Phase 2 |
| D16 | Pre-auth admin limiting *(pending)* | Option A recommended: optional Edge WAF (unverified) + bounded per-isolate memory IP limiter (**not** global DDoS/invocation-exhaustion protection) + in-memory `rna_` verify (0 D1 writes; edge fail-open) vs fail-closed vs Workers `ratelimit` binding (unverified) |

---

## 8. Invariants that must survive implementation

1. `docs/00-master-spec.md` is a **verbatim** copy of the owner's spec. Never edit it. Its SHA-256 is `cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef`.
2. Runtime code edits and production deployments require explicit owner phase approval.
3. One public base URL and RelayNest-issued `rn_...` keys. Clients never receive provider keys.
4. Provider credentials encrypted at rest; masked in API responses; never logged.
5. Free-only is the default and paid models are never selected as a silent fallback.
6. Fallback only within an explicit compatibility group; every requested capability/parameter must be supported by both adapter and model; unknown = unsupported.
7. Never silently drop parameters, truncate output, disable streaming, or switch to a non-streaming/incompatible model.
8. One rate-limit slot per authenticated gateway request, independent of attempts; atomic store; fail closed; admin buckets separate.
9. One `gateway_requests` row per accepted request; one `usage_events` row per attempt.
10. D1 capacity is planned at worst-case fallback, not best case; historical Cloudflare limits are not guaranteed.
11. Metrics preserve `source`, `status`, `coverage`, `observed_at`; persistent D1 observation is not official Cloudflare usage; in-memory counters are temporary.
12. Missing/stale data is `UNAVAILABLE`/`STALE`, never `0`.
13. Overall deadline vs per-attempt timeout semantics are enforced as in `docs/06-routing.md` §9.
14. No chat UI, no prompt composer, no conversation history in the Android app.
15. No automatic paid upgrade, paid binding, or paid resource.
16. No secrets in git, docs, logs, error responses, or the migration ZIP.

---

## 9. Capacity and monitoring reality

- D1 row writes are the binding constraint before Worker request count on the Free plan.
- Worst-case gateway request: default `N = 3` attempts ≈ **15–17 row writes** before cleanup (**19–21** steady-state); schema-max `N = 5` attempts ≈ **23–26 row writes** before cleanup (**29–32** steady-state with `+(N+1)` deletes); post-limiter `N = 0` rejections = **2** writes (**~3** steady-state).
- At an **illustrative unverified** 100,000 rows/day and 5% post-auth admin/cron reserve (`95,000`), realistic steady capacity at `N = 3` is roughly **5k–16k accepted requests/day** (typical **8k–12k/day**), dropping to **~3.0k–4.1k/day** under sustained 5-attempt worst-case fallback. The theoretical single-attempt ceiling is ~23.8k/day and must not be used as a planning number.
- Indefinite `usage_daily` retention (`D4`) causes monotonic long-term D1 storage growth and is monitored against Free D1 limits.
- Historical Cloudflare limits are explicitly **not guaranteed current**. Verify them from official Cloudflare documentation and local D1 instrumentation in Phase 2.
- Persistent local metrics come from committed D1 rows; they can be incomplete after crashes/write failures. Temporary in-memory counters are per-isolate and cannot be aggregated. Neither is official Cloudflare account usage.

---

## 10. Security and secrets

- Provider keys: AES-256-GCM encrypted in D1, versioned key, AAD; never returned after save.
- RelayNest gateway keys: only SHA-256 hash stored; plaintext revealed once at creation/rotation.
- Admin token: only SHA-256 hash in Worker secret; high-entropy `rna_...`; sent over HTTPS only.
- Worker secrets: `CREDENTIAL_ENCRYPTION_KEY`, `OWNER_ADMIN_TOKEN_HASH`, optional `CF_ANALYTICS_TOKEN`.
- CORS denied by default; no cookies; no browser sessions.
- SSRF controls for provider URLs; HTTPS only; no private/localhost targets.
- Audit logs contain safe metadata only.
- The migration package contains **no** `.env`, keys, passwords, tokens, or provider credentials.

---

## 11. Repository, environment, and source-of-truth

**Current local workspace:** `/data/user/0/ai.antigem/files/home/projects/relaynest` (`private -> HAVENORA1/Tikala.git`, `master` `26c1a137` + uncommitted synced `backend/`, `mobile/`, `docs/`, and local Phase A/verification artifacts).
**Remotes (Dual-Repo Architecture):**
- `HAVENORA1/RelayNest` (`main` `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca`)
- `HAVENORA1/Tikala` (`main` `8e9979af99308d2d123fa9ed6cb1a96627a9fc31`, Flutter code `3c0123808dd15e8a34b7328fc5ee1b2db7e05930`)
- `HAVENORA1/relaynest-review-docs` (`main` `86a4f0dd41147dee5d9992a177e520d34d0db26f`)

**Environment facts (this machine):**
- Node (`v26.13.1`), npm, pnpm (`12.22.0`), Java, git, curl, sqlite3 (`3.44.5`) available.
- Flutter/Dart **not installed**; `workerd` unsupported on `android arm64 LE` (Linux GitHub Actions runs Flutter CI & `workerd`).

**Source-of-truth order when documents conflict:**
1. `docs/00-master-spec.md` (owner spec; immutable)
2. Owner's explicit written decisions/approvals (recorded in `PROGRESS.md`)
3. `docs/09-risks-decisions.md` and the other design docs
4. `PROGRESS.md` status/handoff notes
5. This context file / `HANDOFF.md`
6. `NEXT_AGENT_PROMPT.md`, `MIGRATION_GUIDE.md`, `FILE_MANIFEST.md`

If a conflict is material, stop and ask the owner; do not silently choose.

---

## 12. Glossary

| Term | Meaning |
|---|---|
| Gateway request | One authenticated client request, regardless of retries/fallbacks |
| Provider attempt | One call to one provider/model/credential |
| Fallback group | Explicit owner-declared set of interchangeable models, addressed by `public_id` |
| Capability floor | Group-level required capabilities every member must satisfy |
| Effective capability | Adapter capability AND model manifest; unknown = false |
| `rn_` | Prefix of RelayNest gateway API keys |
| `rna_` | Prefix of the owner admin token |
| `local_d1_observed` | Persistent local metric derived from committed D1 rows; not official Cloudflare usage |
| `local_memory_observed` | Per-isolate temporary counter; never aggregated or used for enforcement |
| Free-only | Policy that only `cost_class = 'free'` members are eligible |
| Write budget | Planned D1 row writes/day, computed at worst-case fallback and including admin/cron reserve |
| Gate | Explicit owner approval required before the next phase |

---

## 13. Known limitations (documented, not hidden)

1. Fixed 60 s rate-limit windows allow a burst of up to ~2× the configured rate across a boundary.
2. Rate-limited rejections are not stored in D1; they are visible only in Worker logs/analytics.
3. Local request/attempt metrics can be incomplete after a crash or failed D1 write.
4. Fallback correctness depends on owner-declared capabilities; RelayNest cannot prove behavioral identity.
5. DNS rebinding post-DNS IP resolution is not inspectable in Worker `fetch()` (`ssrf.ts:79-83`); mitigation requires populating `security.provider_host_allowlist`.
6. Pre-auth `/admin/v1/*` uses 0 D1 writes, but a per-isolate in-memory IP limiter is NOT global DDoS protection across PoPs without `[[ratelimits]]` (which is commented out in production `wrangler.toml`).
7. Real OpenRouter/Groq/Gemini/Cerebras inference, live CF GraphQL Analytics, physical Android `FLAG_SECURE`/Keystore hardware verification, and Android release signing are **NOT VERIFIED**.
8. Flutter Stages 5–7 and Account Architecture (`0005_accounts.sql`, Phases B–H) are **NOT IMPLEMENTED**.
9. Production Cloudflare (`relaynest` Worker / `relaynest-db` / `KV` / secrets) is **NOT PROVISIONED AND NOT DEPLOYED**.
