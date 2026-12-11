# RelayNest

**One Gateway. Multiple AI Providers. Full Control.**

RelayNest is a lightweight system that combines multiple AI providers behind one stable, OpenAI-compatible API, plus a Flutter Android **management app** (control panel — not a chat app).

---

## Status *(Phase 0 Aligned — 2026-12-11)*

- **Phase 1 — Architecture & design (`docs/`):** ✅ Approved (`2026-12-09`, `docs/00-master-spec.md` immutable at `cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef`).
- **Phase 2 — Backend (`HAVENORA1/RelayNest`, `main` `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca`):** ✅ Core backend + D1 Daily Write Budget Guard (`0001_init.sql`–`0004_d1_write_budget.sql`) implemented and passing CI (`48750851533`: `typecheck`, `48/48` Node tests, `4/4` `workerd` tests, `wrangler deploy --dry-run`; staging verified earlier on `3e516f7a`). Phase 1B correctness fixes pending next.
- **Phase 2A — Account Architecture (`0005_accounts.sql`):** 📐 **Design only (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`) — migration `0005_accounts.sql` NOT created or applied.**
- **Phase 3 — Flutter Android App (`HAVENORA1/Tikala`, `main` `8e9979af99308d2d123fa9ed6cb1a96627a9fc31`, code `3c0123808dd15e8a34b7328fc5ee1b2db7e05930`):** 🟢 Stages 0–4 implemented & passing CI (`48562247495`: `111/111` mocked tests, `0` analyzer issues, debug APK built; physical device unverified). **Stages 5–7 NOT STARTED.**
- **Production Environment (`relaynest` / `relaynest-db`):** ⛔ **NOT PROVISIONED AND NOT DEPLOYED** (requires separate verification & explicit owner approval).

Current state and progress ledger: [`PROGRESS.md`](PROGRESS.md), [`VERIFICATION_STATUS.md`](VERIFICATION_STATUS.md), [`PHASE_0_COMPLETION_REPORT.md`](PHASE_0_COMPLETION_REPORT.md), and [`docs/audit/README.md`](docs/audit/README.md).

### Dual-Repository Architecture & Historical Package Docs

- **Backend repo (`HAVENORA1/RelayNest`):** `backend/`, `docs/`, CI workflows (`backend-ci.yml`, `staging-verify.yml`), Phase 1–2 docs (`README.md`, `PROGRESS.md`, `HANDOFF.md`, `PROJECT_CONTEXT.md`, `MIGRATION_GUIDE.md`, `NEXT_AGENT_PROMPT.md`, `FILE_MANIFEST.md`).
- **Mobile repo (`HAVENORA1/Tikala`, private):** `mobile/`, `docs/`, `mobile-ci.yml`, Stage 0–4 verification docs, `VERIFICATION_STATUS.md`, `PROGRESS.md`.
- **Public review docs repo (`HAVENORA1/relaynest-review-docs`):** `docs/audit/` (docs-only mirror without secrets or runtime code; `86a4f0dd...`).
- **Master spec immutability:** Do not modify [`docs/00-master-spec.md`](docs/00-master-spec.md) (`cd563628a2f70467258a357a45fc02c19390159953bb8a6558793975471ef1ef`).

---

## What the system will do

- Serve one OpenAI-compatible base URL: `https://<worker>.<subdomain>.workers.dev/v1`
- Issue RelayNest API keys (`rn_...`) that external clients use instead of provider keys
- Route/fallback across OpenRouter, Groq, Gemini, Cerebras, and custom providers
- Keep provider keys encrypted on the backend; never expose them to the app or clients
- Enforce free-only mode by default; never auto-enable paid services
- Report usage/quota with honest source labels (provider-reported / Cloudflare-reported / locally observed / estimated / unavailable)

The Android app manages providers, credentials, fallback groups, models, routing, API keys, usage, hosting metrics, alerts, settings, and backups.

---

## Documentation

| Doc | Content |
|---|---|
| [`docs/01-architecture.md`](docs/01-architecture.md) | System, backend, Worker, Android architecture; flows; folders; dependencies |
| [`docs/02-database.md`](docs/02-database.md) | D1 schema, migrations, retention, queries, KV strategy |
| [`docs/03-api-contract.md`](docs/03-api-contract.md) | Unified gateway contract, RelayNest key lifecycle, admin API, errors |
| [`docs/04-adapters.md`](docs/04-adapters.md) | Adapter interface, provider mappings, streaming, error classification |
| [`docs/05-security.md`](docs/05-security.md) | Threat model, auth, encryption, SSRF, redaction, rotation runbooks |
| [`docs/06-routing.md`](docs/06-routing.md) | Explicit fallback groups, capability checks, eligibility, strategies, cooldown, circuit breaker, timeouts |
| [`docs/07-monitoring.md`](docs/07-monitoring.md) | Usage/quota truth model, persistent vs in-memory local metrics, hosting metrics, alerts, dashboard shape |
| [`docs/08-testing.md`](docs/08-testing.md) | Test strategy and acceptance matrix |
| [`docs/09-risks-decisions.md`](docs/09-risks-decisions.md) | Risks, limitations, decisions awaiting approval |
| [`docs/10-roadmap.md`](docs/10-roadmap.md) | Three-phase plan, gates, handoff protocol |
| [`docs/00-master-spec.md`](docs/00-master-spec.md) | Owner's original specification (verbatim copy) |

---

## Repository layout *(Owner-Approved Dual-Repository Topology)*

- **`HAVENORA1/RelayNest` (`main` `857a37aa...`)**: `backend/`, `docs/`, `.github/workflows/{backend-ci,staging-verify}.yml` (contains NO `mobile/`)
- **`HAVENORA1/Tikala` (`main` `8e9979af...`, code `3c012380...`)**: `mobile/`, `docs/`, `.github/workflows/mobile-ci.yml`, Stage 0–4 reports (contains NO `backend/`)
- **`HAVENORA1/relaynest-review-docs` (`main` `86a4f0dd...`)**: public docs-only audit mirror (`docs/audit/*`)
- **Local workspace (`/data/user/0/ai.antigem/files/home/projects/relaynest`)**: working directory combining `backend/`, `mobile/`, `docs/`, Phase A design docs (`0005_accounts.sql` design only — not created), and audit reports.

---

## Working principles

1. Correctness > reliability > security > maintainability > lightweight UX > visual polish.
2. Never fabricate quotas, usage, or “remaining limit”.
3. Never auto-switch to paid plans/models; free-only is the default.
4. Provider keys never appear in the APK, logs, errors, or responses.
5. Bounded retries; no rate-limit evasion; respect provider Terms of Service.
6. Fallback only within explicit, capability-checked groups; no silent model/parameter downgrade.
7. No chat UI in the management app; the backend works without the phone online.
