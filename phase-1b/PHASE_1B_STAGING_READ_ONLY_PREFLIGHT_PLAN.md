# RelayNest — Phase 1B Fresh Read-Only Staging Preflight Plan (DESIGN ONLY — DO NOT EXECUTE)

**Important Notice:** Historical `Job A` evidence (`48826143591` on `2026-12-11`) showed an empty staging database (`29` settings, `1` active routing policy, `0` providers/credentials/requests, Worker `ffcfe7d8`, secrets `CREDENTIAL_ENCRYPTION_KEY` & `OWNER_ADMIN_TOKEN_HASH`). **Never assume that state remains current.** Before authorizing any future staging deploy, secret check, or test run, execute a fresh strictly read-only preflight using ONLY `CLOUDFLARE_READONLY_API_TOKEN` (`Account Settings:Read`, `Workers Scripts:Read`, `Workers KV Storage:Read`, `D1:Read` — NEVER `D1:Edit`) and `CLOUDFLARE_ACCOUNT_ID`.

> **ZERO SECRET PRINTING RULE:** Every command below prints resource IDs, names, counts, metadata, timestamps, hashes, or secret *names/types* ONLY. **Never** echo, log, or inspect secret values, provider keys, `EPHEM_ADMIN`, or D1 `credentials.encrypted_secret` / `gateway_clients.key_hash`.

---

## Preflight Verification Checklist

### Check 1 — GitHub Workflows, Branch Integrity & Concurrent Operator / CI Activity
- **Purpose:** Confirm no active/queued staging runs, verify branch ancestry, confirm `main` workflow matches audited SHA, and check recent staging deployment activity.
- **Exact Read-Only Commands (GitHub CLI / Git):**
  ```bash
  gh run list --repo HAVENORA1/RelayNest --limit 15 --json databaseId,workflowName,status,conclusion,headBranch,headSha,createdAt,event
  git ls-remote origin refs/heads/main refs/heads/verify/phase-1b-staging-harness refs/heads/fix/phase-1b-jobs-b-g-remediation
  git diff --stat <APPROVED_BACKEND_SHA>..<APPROVED_HARNESS_SHA>
  ```
- **Expected Output:**
  - Zero `queued`, `in_progress`, or `waiting` runs for `RelayNest Phase 1B Staging Verification` or `RelayNest Cloudflare Staging Verification`.
  - `approved_harness_sha` is an ancestor of `origin/verify/phase-1b-staging-harness` and descends from `05890f7f34627d567445b689896aa5eb5e1e4243`.
  - `origin/main:.github/workflows/phase1b-staging-verify.yml` matches the audited canonical workflow SHA-256.
- **Fail-Closed Condition:** Any active/waiting workflow run in group `relaynest-phase1b-staging`, unmerged `approved_harness_sha`, stale `main` workflow YAML, or modified frozen runtime/migration path forces immediate **STOP**.
- **Automation vs Manual:** Commands above are safely automatable; owner must **manually confirm** no out-of-band Cloudflare dashboard, `wrangler`, or operator activity is occurring (`exclusive staging write freeze`).

---

### Check 2 — Cloudflare Account & Staging Worker Identity (`relaynest-staging`)
- **Purpose:** Verify exact Cloudflare account UUID, confirm target Worker `relaynest-staging` exists, inspect latest deployed version ID/timestamp (to decide whether Gate 2 deployment is needed), and check `[env.staging]` `crons = []` config.
- **Exact Read-Only Commands (`CLOUDFLARE_READONLY_API_TOKEN`):**
  ```bash
  curl -sf -H "Authorization: Bearer ${CLOUDFLARE_READONLY_API_TOKEN}" \
    "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}"
  pnpm --dir backend exec wrangler deployments list --env staging
  grep -nE 'name = "relaynest-staging"|database_name|database_id|da6b62e6|crons =' backend/wrangler.toml
  ```
- **Expected Output:**
  - Account API returns `success: true`, `result.id == CLOUDFLARE_ACCOUNT_ID`.
  - `wrangler deployments list --env staging` shows latest deployment UUID, author/source, and UTC timestamp (`Created`), and `[env.staging.triggers] crons = []`.
- **Fail-Closed Condition:** Account ID mismatch, non-200 response, missing `relaynest-staging` script, or modified `backend/wrangler.toml` bindings -> **STOP**.
- **Automation vs Manual:** Safely automatable (`Job A` Steps `harness_verify` + `Verify wrangler.toml` + `identity`); **owner manually reviews** deployed timestamp/version (`ffcfe7d8...` vs newer `05890f7f` deployment) to authorize or skip Gate 2 deploy.

---

### Check 3 — Staging D1 & KV Namespace Identity (`relaynest-db-staging`, `da6b62e6...`)
- **Purpose:** Prove exact target D1 UUID and KV namespace ID before touching any database or cache query.
- **Exact Read-Only Commands:**
  ```bash
  curl -sf -H "Authorization: Bearer ${CLOUDFLARE_READONLY_API_TOKEN}" \
    "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/d1/database/fa9d6e73-3dd8-401d-84df-969e2a84912e"
  # Paginated across all pages until end:
  curl -sf -H "Authorization: Bearer ${CLOUDFLARE_READONLY_API_TOKEN}" \
    "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/storage/kv/namespaces?per_page=100&page=1"
  ```
- **Expected Output:**
  - D1 JSON: `success === true`, `result.uuid === "fa9d6e73-3dd8-401d-84df-969e2a84912e"`, `result.name === "relaynest-db-staging"`.
  - KV JSON: namespace entry matching `id === "da6b62e6f1d946bd95a5526730ad1541"` (`relaynest-kv-staging`).
- **Fail-Closed Condition:** Name/UUID mismatch, paginated KV search misses ID, or HTTP/JSON failure -> **STOP**.
- **Automation vs Manual:** Fully automated inside `Job A` `identity` step.

---

### Check 4 — Staging Migrations & Schema Version (`0001..0004`, No `0005_accounts.sql`)
- **Purpose:** Verify exact schema state using `SELECT`-only queries (`never` `wrangler d1 migrations list`).
- **Exact Read-Only Commands:**
  ```bash
  pnpm --dir backend exec wrangler d1 execute relaynest-db-staging --remote --env staging --json \
    --command "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'd1_migrations';"
  pnpm --dir backend exec wrangler d1 execute relaynest-db-staging --remote --env staging --json \
    --command "SELECT id, name FROM d1_migrations ORDER BY id ASC;"
  pnpm --dir backend exec wrangler d1 execute relaynest-db-staging --remote --env staging --json \
    --command "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name ASC;"
  ```
- **Expected Output:**
  - Batch `success === true`, single result batch.
  - `d1_migrations` rows strictly match `["0001_init.sql", "0002_seed_defaults.sql", "0003_circuit_window.sql", "0004_d1_write_budget.sql"]`.
  - No `accounts` table or unapproved tables; `0005_accounts.sql` absent locally.
- **Fail-Closed Condition:** Missing `d1_migrations`, missing/extra migration rows, local file mismatch, malformed/uncertain JSON, or `batch.success !== true` -> **STOP (`migrations_clean != true`)**.
- **Automation vs Manual:** First two automated by `Job A`; full `sqlite_master` table inventory safely automatable extension.

---

### Check 5 — Incomplete Prior Runs & Active Budget Reservations
- **Purpose:** Guarantee no interrupted harness run (`staging.verify.in_progress`) or active `d1_write_reservations` exist.
- **Exact Read-Only SQL (`wrangler d1 execute ... --json --command`):**
  ```sql
  SELECT id, resource_id, created_at FROM audit_events
  WHERE resource_type = 'staging_verify_run' AND action = 'staging.verify.in_progress'
  ORDER BY created_at DESC;

  SELECT id, request_id, utc_date, status, is_streaming, expires_at, created_at
  FROM d1_write_reservations WHERE status = 'active' ORDER BY created_at DESC;
  ```
- **Expected Output:** `0` rows returned for both queries (`results: []`, `success: true`).
- **Fail-Closed Condition:** `results.length > 0`, `success !== true`, malformed JSON, or invalid row schema -> **STOP** (require owner-authorized `Job G` recovery first).
- **Automation vs Manual:** Incomplete runs automated in `Job A` `db_inspect`; if non-zero, **owner manual recovery decision** required.

---

### Check 6 — Current Row Counts Across All 18 Monitored Metrics/Tables
- **Purpose:** Capture authoritative live baseline counts across every table before mutating tests.
- **Exact Read-Only SQL (`wrangler d1 execute ... --json --command`):**
  ```sql
  SELECT
    (SELECT COUNT(*) FROM providers) AS providers,
    (SELECT COUNT(*) FROM credentials) AS credentials,
    (SELECT COUNT(*) FROM fallback_groups) AS fallback_groups,
    (SELECT COUNT(*) FROM models) AS models,
    (SELECT COUNT(*) FROM gateway_clients) AS gateway_clients,
    (SELECT COUNT(*) FROM gateway_requests) AS gateway_requests,
    (SELECT COUNT(*) FROM usage_events) AS usage_events,
    (SELECT COUNT(*) FROM usage_daily) AS usage_daily,
    (SELECT COUNT(*) FROM audit_events) AS audit_events,
    (SELECT COUNT(*) FROM alert_events) AS alert_events,
    (SELECT COUNT(*) FROM hosting_metrics) AS hosting_metrics,
    (SELECT COUNT(*) FROM d1_write_budget_daily) AS d1_write_budget_daily,
    (SELECT COUNT(*) FROM d1_write_reservations) AS total_reservations,
    (SELECT COUNT(*) FROM d1_write_reservations WHERE status = 'active') AS active_reservations,
    (SELECT COUNT(*) FROM quota_snapshots) AS quota_snapshots,
    (SELECT COUNT(*) FROM rate_limit_windows) AS rate_limit_windows,
    (SELECT COUNT(*) FROM rotation_state) AS rotation_state,
    (SELECT COUNT(*) FROM settings) AS settings;
  ```
- **Expected Output:** Single batch (`success === true`), 1 object row with all 18 fields as non-negative safe integers. Note any non-zero `credentials`, `providers`, `gateway_clients`, `d1_write_budget_daily`, or `rate_limit_windows`!
- **Fail-Closed Condition:** Missing field, negative/non-integer count, `batch.success !== true`, OR unexpected `credentials > 0` -> **STOP** and ask owner before proceeding.
- **Automation vs Manual:** Automated in `Job A`; **owner manually confirms** baseline counts (especially if non-empty).

---

### Check 7 — Detailed Baseline Inventory (Entities, Budget Records, Audit/Alert/Hosting, Settings & Routing)
- **Purpose:** If Check 6 shows non-zero application/log rows (or to audit `d1_write_budget_daily` & `routing_policies` directly), inspect safe non-secret metadata without printing ciphertexts or key hashes.
- **Exact Read-Only SQL (`wrangler d1 execute ... --json --command`):**
  ```sql
  SELECT id, name, base_url, adapter_type, enabled, health_status, priority FROM providers ORDER BY id ASC;
  SELECT id, provider_id, label, encryption_key_version, enabled, health_status, consecutive_failures FROM credentials ORDER BY id ASC; -- omits encrypted_secret & key_fingerprint!
  SELECT id, public_id, display_name, enabled FROM fallback_groups ORDER BY id ASC;
  SELECT id, provider_id, group_id, upstream_model_id, cost_class, enabled FROM models ORDER BY id ASC;
  SELECT id, label, key_prefix, key_last4, enabled, rate_limit_per_min, revoked_at FROM gateway_clients ORDER BY id ASC; -- omits key_hash!
  SELECT utc_date, reserved_writes, observed_writes, estimated_writes, highest_stage_alert, updated_at FROM d1_write_budget_daily ORDER BY utc_date DESC LIMIT 10;
  SELECT id, action, resource_type, resource_id, created_at FROM audit_events ORDER BY created_at DESC LIMIT 20;
  SELECT id, type, severity, resource_type, resource_id, resolved_at, created_at FROM alert_events ORDER BY created_at DESC LIMIT 20;
  SELECT id, metric_name, metric_value, status, source, coverage, observed_at FROM hosting_metrics ORDER BY observed_at DESC LIMIT 20;
  SELECT scope, window_start, count, expires_at FROM rate_limit_windows ORDER BY window_start DESC LIMIT 20;
  SELECT key, value_json FROM settings ORDER BY key ASC;
  SELECT id, selection_strategy, free_only, auto_routing_enabled, max_total_attempts, max_per_provider_attempts, request_timeout_ms, cooldown_seconds, circuit_failure_threshold, circuit_window_seconds, circuit_cooldown_seconds, retry_policy_json, is_active FROM routing_policies ORDER BY id ASC;
  ```
- **Expected Output:** All queries return single valid D1 JSON batch (`success: true`). For `Job E` readiness, `todayUtc` `d1_write_budget_daily` effective writes (`max(observed, estimated) + reserved`, and `legacySeedFloor = gw*6 + att*9`) must be `<= 80`, `security.d1_write_guard_enabled` expected `'false'` (or documented), and `gateway.stream_max_duration_ms <= 600000`.
- **Fail-Closed Condition:** Non-empty `credentials` (`> 0`), `effectiveExistingUsed > 80` for `Job E`, duplicate/malformed `settings`, missing active `routing_policies`, or unexplained existing `gateway_clients` (external clients can break write freeze!) -> **STOP**.
- **Automation vs Manual:** `settings` and `routing_policies` automated by `Job A`; entity/log/budget detail queries run read-only under `Job A` / operator preflight and require **manual owner review** if non-empty.

---

### Check 8 — Staging KV Key Inventory, Value Hash, Metadata & Expiration (`da6b62e6...`)
- **Purpose:** Inspect BOTH `models:public:v1` AND full paginated namespace key list to see whether ANY key exists and verify TTL margin.
- **Exact Read-Only REST Calls (`CLOUDFLARE_READONLY_API_TOKEN`):**
  ```bash
  # 1. Paginated full namespace key listing (20 pages max, limit=100; fail if cursor hits page cap)
  curl -sf -H "Authorization: Bearer ${CLOUDFLARE_READONLY_API_TOKEN}" \
    "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/storage/kv/namespaces/da6b62e6f1d946bd95a5526730ad1541/keys?limit=100"

  # 2. Exact models:public:v1 value check (404 expected if empty/expired; compute SHA-256 only, print hash & length, not raw value)
  curl -s -o /tmp/kv_models.bin -w "%{http_code}\n" -H "Authorization: Bearer ${CLOUDFLARE_READONLY_API_TOKEN}" \
    "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/storage/kv/namespaces/da6b62e6f1d946bd95a5526730ad1541/values/models%3Apublic%3Av1"
  ```
- **Expected Output:**
  - Either `404` (`KEY_ABSENT`), OR `200` with `expiration === null` (`NO_EXPIRATION`), OR remaining TTL `>= 2100s` (`35 min`)!
  - Note: If runtime recently cached `models:public:v1` with `expirationTtl = 300`, wait up to `300s` for natural expiry before starting `Gate 2`/`Gate 4`.
- **Fail-Closed Condition:** HTTP error (`!= 200 && != 404`), truncated pagination (`cursor` still present after 20 pages), `200` value missing from `/keys` listing (`KV_METADATA_READ_FAILED`), OR `0 < remainingSeconds < 2100` (`INSUFFICIENT_REMAINING_LIFETIME`) -> **STOP**.
- **Automation vs Manual:** `models:public:v1` automated in `Job A`; waiting out a 300s cache TTL if present requires **manual owner pause/re-check**.

---

### Check 9 — Worker & GitHub Secret Names-Only Presence Audit
- **Purpose:** Verify required secret names exist without reading, logging, or altering any secret values.
- **Exact Read-Only Commands:**
  ```bash
  # Cloudflare staging Worker secret NAMES only (NOT values):
  curl -sf -H "Authorization: Bearer ${CLOUDFLARE_READONLY_API_TOKEN}" \
    "https://api.cloudflare.com/client/v4/accounts/${CLOUDFLARE_ACCOUNT_ID}/workers/scripts/relaynest-staging/secrets" | jq -r '.result[] | "\(.name):\(.type)"'

  # GitHub repo & staging Environment secret NAMES only (requires repo admin read or gh auth):
  gh secret list --repo HAVENORA1/RelayNest --json name,updatedAt
  gh secret list --repo HAVENORA1/RelayNest --env staging --json name,updatedAt
  ```
- **Expected Output:**
  - Worker secrets: `CREDENTIAL_ENCRYPTION_KEY:secret_text`, `OWNER_ADMIN_TOKEN_HASH:secret_text` (and optionally `CF_ANALYTICS_TOKEN`, `CF_ACCOUNT_ID`).
  - GitHub Repository secrets: `CLOUDFLARE_READONLY_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`.
  - GitHub `staging` Environment secrets (needed before write gates only): `CLOUDFLARE_STAGING_WRITE_API_TOKEN` (+ optional `STAGING_CREDENTIAL_ENCRYPTION_KEY` ONLY if `CREDENTIAL_ENCRYPTION_KEY` were absent; + optional `STAGING_TEST_*` ONLY if disposable keys enabled).
- **Fail-Closed Condition:** API error, non-array result, or missing required secret names for the intended gate -> **STOP** (never print secret values).
- **Automation vs Manual:** Worker secret names automated in `Job A` `identity`; GitHub secret presence requires **manual owner confirmation** (since `CLOUDFLARE_READONLY_API_TOKEN` cannot read GitHub Actions secrets).

---

### Summary — Automation vs Owner Confirmation Split

| Preflight Check | Safely Automatable in `Job A`? | Requires Manual Owner Confirmation? |
|---|---|---|
| Git/branch/workflow hash & `wrangler.toml` (`Check 1, 2`) | Partial (`Job A` checks `wrangler.toml` & harness; `gh run list` can be scripted read-only) | **YES** — confirm no concurrent operator/dashboard edits (exclusive staging freeze) |
| CF Account / D1 / KV IDs (`Check 2, 3`) | **YES** (`Job A`) | Optional review of `wrangler deployments list` version timestamp |
| `d1_migrations` `SELECT`-only & 18 table counts (`Check 4, 5, 6`) | **YES** (`Job A`) | **YES** — owner must review live counts if different from historical empty baseline |
| Detailed entity/budget/log queries (`Check 7`) | Safe read-only SQL extension | **YES** — owner confirms whether pre-existing records (`budget > 0`, `clients > 0`) permit Gate 4 |
| KV `models:public:v1` value hash, meta, TTL (`Check 8`) | **YES** (`Job A`) | **YES** — if `< 2100s` TTL exists, wait <= 5m and re-verify |
| Worker & GitHub secret names-only (`Check 9`) | Worker secret names **YES** (`Job A`); GitHub secret names via `gh` | **YES** — owner confirms `environment: staging` rules (`HAVENORA1`) & tokens |
