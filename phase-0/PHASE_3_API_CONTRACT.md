# RelayNest — Phase 3 Step 2: Backend API Contract Analysis

- **Project:** RelayNest
- **Date:** 2026-12-10
- **Scope:** Complete, code-verified inventory of every implemented HTTP route and explicitly missing/unimplemented endpoints in `backend/src/` (`67a99b8b81f90b216b7928f7f19e963e81f54e03` base; HTTP shapes unchanged in `HAVENORA1/RelayNest` `main` `857a37aa4b87e1cd3464d48f61ca617ebcfd3fca`, which added `0004_d1_write_budget.sql` guard enforcement).
- **Pre-Stage-5 Forward Design & Phase 0 Alignment Note (`ACCOUNT_ARCHITECTURE_PHASE_A_DESIGN.md`, Revision 6 + Phase 0 Reconciliation — `DESIGN ONLY`, `0005_accounts.sql` NOT CREATED):** Per owner decision, **Phase 1B** (targeted backend fixes) and **Phase 2A** (`0005_accounts.sql`, renumbered from `0004_accounts.sql`) execute **before** Flutter Stages 5–7: extending the API cleanly for `/admin/v1/accounts*`, trigger-safe `DELETE /accounts/:id` (`9/9` local SQLite tests passed; parallel HTTP races/`workerd` not executed), strict 9-case `/test`, `model_account_eligibility`, `1`-slot-per-Account fairness (`max_per_provider_attempts: 1..5`, default `1`), `d1-write-accounting.ts` reconciliation atop `0004_d1_write_budget.sql`, `/v1/models` path checks, `usage/summary?group_by=account`, and `BackupService` `schema_version: 2`.
- **Evidence Standard:** Every endpoint, schema, field, and status code below is cited directly from `backend/src/index.ts`, `backend/src/routes/**`, `backend/src/schemas/**`, `backend/src/middleware/**`, `backend/src/services/**`, and `backend/src/utils/errors.ts`.

---

## 1. Global HTTP Conventions & Error Envelope (`VERIFIED`)

### 1.1 Global Middleware (`backend/src/index.ts:48-50,83-94`)
- **Request ID:** `requestIdMiddleware` (`src/middleware/request-id.middleware.ts:8-17`) generates `req_<uuid>` and sets `x-request-id` on every response (including `404` and error responses).
- **CORS:** `corsMiddleware` (`src/middleware/cors.middleware.ts:9-23`) emits **no** `Access-Control-Allow-*` headers and rejects every `OPTIONS` preflight with HTTP `403` (`code: "forbidden"`).
- **Rate-Limit Headers:** Routes guarded by D1 rate limiters (`POST /v1/chat/completions`, all `/admin/v1/*` routes after auth) attach `x-ratelimit-limit`, `x-ratelimit-remaining`, and `x-ratelimit-reset` (seconds) on success and errors (`rate-limit.middleware.ts:29-31,64-66`, `error.middleware.ts:16-21`). `429` responses include `retry-after`.
- **JSON Body Parsing (`src/middleware/validation.middleware.ts:7-109`):**
  - If `content-type` header is present, its media type must be `application/json` or `*+json` (else `400 invalid_request`).
  - Body is byte-counted before `JSON.parse`: exceeds `gateway.body_limit_bytes` (default `2097152` B) or `admin.body_limit_bytes` (default `262144` B) -> `413 payload_too_large`.
  - Empty body or malformed JSON -> `400 invalid_request`.

### 1.2 Standard Error Envelope (`src/utils/errors.ts:76-104`, `src/middleware/error.middleware.ts:9-47`)
```json
{
  "error": {
    "code": "validation_failed",
    "message": "Request validation failed.",
    "type": "invalid_request_error",
    "param": null,
    "retryable": false,
    "request_id": "req_...",
    "retry_after_seconds": 12,
    "provider": "OpenRouter",
    "model": "fast-free",
    "missing_features": ["streaming"],
    "reason": "free_only",
    "details": [{ "path": "name", "message": "Required" }]
  }
}
```
*(Optional fields `retry_after_seconds`, `provider`, `model`, `missing_features`, `reason`, `details` appear only when applicable.)*

Implemented `ErrorCode` values (`src/utils/errors.ts:8-28`): `invalid_request`, `unsupported_parameter`, `streaming_not_supported`, `no_compatible_candidate`, `content_not_supported`, `auto_routing_disabled`, `invalid_api_key`, `unauthorized`, `forbidden`, `model_not_found`, `not_found`, `conflict`, `payload_too_large`, `validation_failed`, `rate_limited`, `provider_error`, `provider_auth_error`, `no_provider_available`, `service_unavailable`, `provider_timeout`.

---

## 2. Public Health & Gateway Endpoints

### 2.1 `GET /health` and `GET /v1/health` (`VERIFIED`)
- **Source:** `src/routes/health.routes.ts:12-21`, `src/services/health.service.ts:8-35`
- **Authentication:** None (public, 0 D1 writes)
- **Required Headers:** None
- **Parameters:** None
- **Request Body Schema:** None
- **Success Response (`200`):**
  ```json
  { "status": "ok", "version": "0.1.0", "time": "2026-12-10T05:05:22.257Z", "request_id": "req_..." }
  ```
- **Error Response (`503` when `SELECT 1 AS ok` fails):**
  ```json
  { "status": "degraded", "version": "0.1.0", "time": "...", "request_id": "req_..." }
  ```
  *(Note: Health `503` uses the `{ status: "degraded", ... }` shape rather than `{ error: ... }`.)*
- **HTTP Status Codes:** `200`, `503`, `403` (if `OPTIONS`)
- **Streaming:** No

### 2.2 `GET /v1/models` (`VERIFIED`)
- **Source:** `src/routes/models.routes.ts:12-17`, `src/services/routing.service.ts:120-177`
- **Authentication:** Gateway key (`Authorization: Bearer rn_...`, length `>= 16`, active & unrevoked in `gateway_clients`)
- **Required Headers:** `Authorization: Bearer rn_<token>`
- **Parameters:** None
- **Request Body Schema:** None
- **Success Response (`200`):** OpenAI list of eligible `fallback_groups.public_id`s (plus `"auto"` if `auto_routing_enabled = 1`), filtered by `free_only` and capability floor, cached in KV `models:public:v1` (`300s`):
  ```json
  {
    "object": "list",
    "data": [
      { "id": "auto", "object": "model", "created": 1796879171, "owned_by": "relaynest" },
      { "id": "fast-free", "object": "model", "created": 1796879100, "owned_by": "relaynest" }
    ]
  }
  ```
- **Error Response:** Standard `{ error: ... }` envelope
- **HTTP Status Codes:** `200`, `401` (`invalid_api_key`), `403` (`OPTIONS`), `503` (`service_unavailable`)
- **Streaming:** No

### 2.3 `POST /v1/chat/completions` (`VERIFIED` on mocked providers; live provider calls `NOT VERIFIED`)
- **Source:** `src/routes/gateway.routes.ts:17-127`, `src/schemas/gateway.schema.ts:4-252`, `src/services/execution.service.ts:43-856`
- **Authentication:** Gateway key (`Authorization: Bearer rn_...`), plus atomic D1 fixed-window rate limiter (`gw:<client_id>`, optional `gw_daily:<client_id>`)
- **Required Headers:** `Authorization: Bearer rn_<token>`, `Content-Type: application/json`
- **Parameters:** None (URL/query)
- **Request Body Schema (`validateChatCompletionBody`, strict allowlist `gateway.schema.ts:4-47`):**
  - **Required:**
    - `model` (`string`, trimmed `1..200`, `"auto"` or `fallback_groups.public_id`)
    - `messages` (`array`, length `1..200`; each item strictly `{ role: "system" | "user" | "assistant", content: string }`, total text chars `<= gateway.message_text_limit_chars` default `100000`)
  - **Optional:**
    - `temperature` (`number`, finite, `0..2`)
    - `top_p` (`number`, finite, `0..1`)
    - `max_tokens` (`int`, `1..1000000`)
    - `max_completion_tokens` (`int`, `1..1000000`; must equal `max_tokens` if both present)
    - `stop` (`string` `1..512` or `string[]` `1..4` items each `1..512`)
    - `presence_penalty` (`number`, `-2..2`)
    - `frequency_penalty` (`number`, `-2..2`)
    - `seed` (`int`)
    - `stream` (`boolean`, default `false`)
    - `stream_options` (`{ include_usage?: boolean }`, valid only when `stream === true`)
    - `user` (`string`, `1..256`)
    - `n` (`int`, only `1` supported)
  - *Any unknown field or non-string content -> `400 unsupported_parameter` / `content_not_supported`.*
- **Success Response:**
  - **Non-streaming (`200 application/json`):**
    Headers include `x-request-id`, `x-ratelimit-*`, `x-relaynest-provider`, `x-relaynest-upstream-model`.
    ```json
    {
      "id": "chatcmpl-rn_...",
      "object": "chat.completion",
      "created": 1765284000,
      "model": "<resolved_group_public_id>",
      "choices": [{ "index": 0, "message": { "role": "assistant", "content": "..." }, "finish_reason": "stop" }],
      "usage": { "prompt_tokens": 12, "completion_tokens": 7, "total_tokens": 19 }
    }
    ```
    *(Note: `usage` is omitted if upstream provider did not report usage.)*
  - **Streaming (`200 text/event-stream; charset=utf-8`):**
    Emits `data: {"id":"chatcmpl-rn_...","object":"chat.completion.chunk","created":...,"model":"<public_id>","choices":[...]}\n\n`, optional final usage chunk if `include_usage: true` and provider returned usage, then `data: [DONE]\n\n` (or `encodeSseErrorEvent` on mid-stream error/timeout).
- **Error Response:** Standard `{ error: ... }` envelope
- **HTTP Status Codes:** `200`, `400` (`invalid_request`, `unsupported_parameter`, `content_not_supported`, `auto_routing_disabled`, `streaming_not_supported`, `no_compatible_candidate`), `401` (`invalid_api_key`), `404` (`model_not_found`), `413` (`payload_too_large`), `429` (`rate_limited`), `499` (client disconnect pre-stream), `500`, `502` (`provider_error`, `provider_auth_error`), `503` (`no_provider_available`, `service_unavailable`), `504` (`provider_timeout`)
- **Streaming:** **Yes** (`stream: true`, SSE; gated by adapter & model `capabilities.streaming === true`)

---

## 3. Admin Control Plane Endpoints (`/admin/v1/*`)

**Common Rules for ALL `/admin/v1/*` Routes (`backend/src/index.ts:60-81`):**
- **Authentication:** Required on every route: `Authorization: Bearer rna_<token>` (`length >= 16`, SHA-256 constant-time match against `OWNER_ADMIN_TOKEN_HASH`).
- **Rate Limiting:** Pre-auth IP limiter (`RATE_LIMITER` if bound + `InMemoryIpLimiter`, `300/min`, `30/min` on `admin_ip:unknown` in prod) -> Admin Auth -> Post-auth D1 `admin:global` (`120/min` default).
- **Common Headers:** Required: `Authorization: Bearer rna_<token>` (plus `Content-Type: application/json` on `POST`/`PATCH`).
- **Common Error Codes:** All `/admin/v1/*` routes can return `401 unauthorized`, `403 forbidden` (`OPTIONS`), `429 rate_limited`, `500 service_unavailable`, `503 service_unavailable`. Write routes accepting JSON can also return `400 invalid_request`, `413 payload_too_large`, `422 validation_failed`.
- **Streaming:** **No** (`application/json` only across all admin routes).

### 3.1 Session, Dashboard & Diagnostics

| Endpoint | Source | Params / Body | Success Response (`200`) | Extra Status Codes |
|---|---|---|---|---|
| `GET /admin/v1/session` (`VERIFIED`) | `session.routes.ts:11-24` | None | `{ "data": { "authenticated": true, "role": "owner", "app_version": "0.1.0", "environment": "production"\|..., "time": ISO8601 } }` *(Does NOT return `gateway_base_url`)* | Standard admin errors |
| `GET /admin/v1/dashboard` (`VERIFIED`) | `dashboard.routes.ts:18-158` | None | `{ "data": { "gateway_base_url": "<origin>/v1", "providers": ProviderDto[], "credentials": (MaskedCredentialDto & { quota })[], "keys": MaskedKeyDto[], "groups": FallbackGroupDto[], "models": ModelDto[], "routing": RoutingPolicyDto, "usage_today": { "date", "gateway_requests": MetricEnvelope, "provider_attempts": MetricEnvelope, "attempt_success": MetricEnvelope, "attempt_failure": MetricEnvelope, "tokens": { "provider_reported": { input, output, total, source, status, coverage, observed_at }, "estimated": { ... } } }, "recent_requests": RecentRequestDto[] (max 10), "hosting": HostingReport, "alerts": AlertEventRow[] (open, max 50) } }` | Standard admin errors |
| `GET /admin/v1/diagnostics` (`VERIFIED`) | `diagnostics.routes.ts:15-54` | None | `{ "data": { "app_version": "0.1.0", "environment": string, "bindings": { "d1_configured": bool, "kv_configured": bool, "edge_rate_limiter_bound": bool, "analytics_configured": bool }, "encryption": { "active_version": number, "available_versions": number[] }, "pre_auth_isolate_limiter": { "status": "temporary", "note": string, "trackedKeys": number, "maxEntries": number, "isolateStartedAt": number, "totalPreAuthSeen": number } } }` | Standard admin errors |

### 3.2 Providers (`backend/src/routes/admin/providers.routes.ts`)

| Endpoint | Source | Params & Request Body Schema | Success Format | Status Codes |
|---|---|---|---|---|
| `GET /admin/v1/providers` (`VERIFIED`) | `providers.routes.ts:17-21` | None | `200`: `{ "data": ProviderDto[] }` (`ProviderDto`: `id, name, base_url, adapter_type, auth_type, auth_header_name, request_path, extra_headers, enabled, priority, timeout_ms, fallback_enabled, health_status, consecutive_failures, circuit_open_until, last_error_code, last_health_check_at, created_at, updated_at`) | `200`, std admin |
| `GET /admin/v1/providers/:id` (`VERIFIED`) | `providers.routes.ts:23-27` | Path `:id` | `200`: `{ "data": ProviderDto }` | `200`, `404 not_found`, std admin |
| `POST /admin/v1/providers` (`VERIFIED`) | `providers.routes.ts:29-36`, `admin.schema.ts:32-62` | Strict JSON: **Req:** `name` (`1..80`), `base_url` (`8..512`, SSRF-checked), `adapter_type` (`openai_compatible`\|`gemini`\|`generic_http`), `auth_type` (`bearer`\|`x_goog_api_key`\|`custom_header`). **Opt:** `auth_header_name` (`1..64`\|null; req if `custom_header`), `request_path` (`1..256`\|null; must start `/`), `extra_headers` (`Record<string,string>`, max 20, SSRF-blocked headers), `enabled` (`bool`), `priority` (`int 1..10000`), `timeout_ms` (`int 1000..120000`, `<= platform.max_request_duration_ms` if verified), `fallback_enabled` (`bool`). | `201`: `{ "data": ProviderDto }` | `201`, `400`, `409 conflict`, `413`, `422`, std admin |
| `PATCH /admin/v1/providers/:id` (`VERIFIED`) | `providers.routes.ts:38-45`, `admin.schema.ts:64-78` | Path `:id`. Strict JSON: all fields from create are **Optional**. *(Note: `reset_health` is NOT in schema)* | `200`: `{ "data": ProviderDto }` | `200`, `400`, `404`, `409`, `413`, `422`, std admin |
| `DELETE /admin/v1/providers/:id` (`VERIFIED`) | `providers.routes.ts:47-52` | Path `:id`. Cascades `models` and `credentials`. | `200`: `{ "data": { "deleted": true, "id": string } }` | `200`, `404`, std admin |
| `POST /admin/v1/providers/:id/test` (`VERIFIED` w/ mock; live `NOT VERIFIED`) | `providers.routes.ts:54-61`, `provider.service.ts:273-373` | Path `:id`. No body required. Uses first enabled credential (or first credential). *(Caveat: `generic_http` always fails test and mutates provider health to `degraded` + raises alert!)* | `200`: `{ "data": { "ok": bool, "latency_ms": number, "message": string, "credential_id": string } }` | `200`, `400 invalid_request` (no credential), `404`, `422` (SSRF check), std admin |
| `GET /admin/v1/providers/:id/remote-models` (`VERIFIED` w/ mock; live `NOT VERIFIED`) | `providers.routes.ts:63-70`, `provider.service.ts:375-446` | Path `:id`. Requires credential for adapters with `listRemoteModels`. | `200`: `{ "data": { "supported": bool, "models": Array<{ id, displayName?, contextLength?, costClassHint? }> } }` | `200`, `400` (no credential), `404`, `422` (SSRF), `502 provider_error`, std admin |

### 3.3 Credentials & Quotas (`backend/src/routes/admin/credentials.routes.ts`)

| Endpoint | Source | Params & Request Body Schema | Success Format | Status Codes |
|---|---|---|---|---|
| `GET /admin/v1/providers/:providerId/credentials` (`VERIFIED`) | `credentials.routes.ts:17-21` | Path `:providerId` | `200`: `{ "data": MaskedCredentialDto[] }` (`id, provider_id, label, key_fingerprint, encryption_key_version, enabled, health_status, cooldown_until, consecutive_failures, last_used_at, last_error_code, last_tested_at, created_at, updated_at`) | `200`, `404`, std admin |
| `POST /admin/v1/providers/:providerId/credentials` (`VERIFIED`) | `credentials.routes.ts:23-30`, `admin.schema.ts:80-86` | Path `:providerId`. Strict JSON: **Req:** `label` (`1..80`), `secret` (`4..2048`). **Opt:** `enabled` (`bool`). | `201`: `{ "data": MaskedCredentialDto }` *(never returns `secret` or ciphertext)* | `201`, `400`, `404`, `413`, `422`, `503` (missing encryption key), std admin |
| `PATCH /admin/v1/credentials/:id` (`VERIFIED`) | `credentials.routes.ts:32-39`, `admin.schema.ts:88-94` | Path `:id`. Strict JSON: **Opt:** `label` (`1..80`), `enabled` (`bool`), `reset_health` (`bool`; resets `health_status='unknown'`, `cooldown_until=null`). | `200`: `{ "data": MaskedCredentialDto }` | `200`, `400`, `404`, `413`, `422`, std admin |
| `DELETE /admin/v1/credentials/:id` (`VERIFIED`) | `credentials.routes.ts:41-46` | Path `:id` | `200`: `{ "data": { "deleted": true, "id": string } }` | `200`, `404`, std admin |
| `POST /admin/v1/credentials/:id/test` (`VERIFIED` w/ mock; live `NOT VERIFIED`) | `credentials.routes.ts:48-55`, `credential.service.ts:174-273` | Path `:id`. No body required. *(Note: failure sets `health_status='invalid'` & raises critical alert)* | `200`: `{ "data": { "ok": bool, "latency_ms": number, "message": string, "credential": MaskedCredentialDto } }` | `200`, `404`, `422` (SSRF), std admin |
| `GET /admin/v1/quotas` (`VERIFIED`) | `credentials.routes.ts:57-61`, `quota.service.ts:72-114` | None | `200`: `{ "data": Array<{ credential_id, provider_id, label, status: "live"\|"unavailable", message?, snapshots: Array<{ metric, period, limit, remaining, reset_at, reset_note?, source, observed_at }> }> }` | `200`, std admin |

### 3.4 Fallback Groups & Models (`groups.routes.ts`, `models.routes.ts`)

| Endpoint | Source | Params & Request Body Schema | Success Format | Status Codes |
|---|---|---|---|---|
| `GET /admin/v1/groups` (`VERIFIED`) | `groups.routes.ts:17-21` | None | `200`: `{ "data": FallbackGroupDto[] }` (`id, public_id, display_name, required_capabilities, notes, enabled, created_at, updated_at`) | `200`, std admin |
| `GET /admin/v1/groups/:id` (`VERIFIED`) | `groups.routes.ts:23-27` | Path `:id` | `200`: `{ "data": FallbackGroupDto & { members: Array<{ id, provider_id, upstream_model_id, display_name, cost_class, enabled, capabilities, max_output_tokens }> } }` | `200`, `404`, std admin |
| `POST /admin/v1/groups` (`VERIFIED`) | `groups.routes.ts:29-36`, `admin.schema.ts:96-126` | Strict JSON: **Req:** `public_id` (`1..128`, regex `^[a-zA-Z0-9][a-zA-Z0-9._:/-]{0,127}$`, `!= "auto"`), `display_name` (`1..120`). **Opt:** `required_capabilities` (`{ text_chat: true, streaming?: bool, params?: Record<string,bool>, roles?: { system?, user?, assistant? } }`), `notes` (`<=1000`\|null), `enabled` (`bool`). | `201`: `{ "data": FallbackGroupDto }` | `201`, `400`, `409 conflict`, `413`, `422`, std admin |
| `PATCH /admin/v1/groups/:id` (`VERIFIED`) | `groups.routes.ts:38-45`, `admin.schema.ts:128-143` | Path `:id`. Strict JSON: all create fields optional. Re-validates enabled member models if `required_capabilities` changes (`422` + `missing_features`). | `200`: `{ "data": FallbackGroupDto }` | `200`, `400`, `404`, `409`, `413`, `422`, std admin |
| `DELETE /admin/v1/groups/:id` (`VERIFIED`) | `groups.routes.ts:47-52` | Path `:id`. Batch-deletes group + member `models`. | `200`: `{ "data": { "deleted": true, "id": string } }` | `200`, `404`, std admin |
| `GET /admin/v1/models` (`VERIFIED`) | `models.routes.ts:17-23` | Query opt: `?provider_id=`, `?group_id=` | `200`: `{ "data": ModelDto[] }` (`id, provider_id, group_id, upstream_model_id, display_name, cost_class, enabled, capabilities, context_length, max_output_tokens, metadata, created_at, updated_at`) | `200`, std admin |
| `POST /admin/v1/models` (`VERIFIED`) | `models.routes.ts:25-32`, `admin.schema.ts:195-208` | Strict JSON: **Req:** `provider_id`, `group_id`, `upstream_model_id` (`1..200`), `display_name` (`1..120`). **Opt:** `cost_class` (`free`\|`paid`\|`unknown`), `enabled` (`bool`), `capabilities` (`{ text_chat, streaming, params, roles?, source?, verified? }`), `context_length` (`int 1..10M`\|null), `max_output_tokens` (`int 1..1M`\|null), `metadata` (`Record<string,unknown>`; `metadata.generic_http` required & validated via `GenericHttpMappingSchema` when provider is `generic_http`). | `201`: `{ "data": ModelDto }` | `201`, `400`, `404` (missing provider/group), `409` (duplicate in group), `413`, `422` (floor or mapping fail), std admin |
| `PATCH /admin/v1/models/:id` (`VERIFIED`) | `models.routes.ts:34-41`, `admin.schema.ts:210-222` | Path `:id`. Strict JSON: `group_id`, `upstream_model_id`, `display_name`, `cost_class`, `enabled`, `capabilities`, `context_length`, `max_output_tokens`, `metadata` (all optional). Re-validates group floor & `generic_http` mapping. | `200`: `{ "data": ModelDto }` | `200`, `400`, `404`, `409`, `413`, `422`, std admin |
| `DELETE /admin/v1/models/:id` (`VERIFIED`) | `models.routes.ts:43-48` | Path `:id` | `200`: `{ "data": { "deleted": true, "id": string } }` | `200`, `404`, std admin |
| `POST /admin/v1/models/:id/test` (`VERIFIED` w/ mock) | `models.routes.ts:50-57`, `model.service.ts:322-409` | Path `:id`. Checks `adapter.listRemoteModels` for `upstream_model_id`. | `200`: `{ "data": { "ok": bool, "available": bool \| null, "message": string } }` | `200`, `404`, std admin |

### 3.5 RelayNest Gateway API Keys (`backend/src/routes/admin/keys.routes.ts`)

| Endpoint | Source | Params & Request Body Schema | Success Format | Status Codes |
|---|---|---|---|---|
| `GET /admin/v1/keys` (`VERIFIED`) | `keys.routes.ts:13-17` | None | `200`: `{ "data": MaskedKeyDto[] }` (`id, label, key_prefix, key_last4, enabled, rate_limit_per_min, created_at, last_used_at, revoked_at`) | `200`, std admin |
| `POST /admin/v1/keys` (`VERIFIED`) | `keys.routes.ts:19-26`, `admin.schema.ts:224-229` | Strict JSON: **Req:** `label` (`1..80`). **Opt:** `rate_limit_per_min` (`int 1..1000` \| null). | `201`: `{ "data": MaskedKeyDto & { "key": "rn_..." } }` *(plaintext `key` shown ONCE)* | `201`, `400`, `413`, `422`, std admin |
| `POST /admin/v1/keys/:id/revoke` & `DELETE /admin/v1/keys/:id` (`VERIFIED`) | `keys.routes.ts:28-38` | Path `:id`. Sets `enabled = 0, revoked_at = COALESCE(revoked_at, now)`. | `200`: `{ "data": MaskedKeyDto }` | `200`, `404`, std admin |
| `POST /admin/v1/keys/:id/rotate` (`VERIFIED`) | `keys.routes.ts:40-44` | Path `:id`. Atomically revokes old key and creates replacement preserving `label` and `rate_limit_per_min`. | `200`: `{ "data": { "revoked": MaskedKeyDto, "created": MaskedKeyDto & { "key": "rn_..." } } }` *(plaintext `key` shown ONCE)* | `200`, `404`, std admin |

### 3.6 Routing Policy, Usage, Hosting, Alerts, Settings, Backup, Audit

| Endpoint | Source | Params & Request Body Schema | Success Format | Status Codes |
|---|---|---|---|---|
| `GET /admin/v1/routing` (`VERIFIED`) | `routing.routes.ts:38-42` | None | `200`: `{ "data": RoutingPolicyDto }` (`id, selection_strategy, free_only, auto_routing_enabled, max_total_attempts, max_per_provider_attempts, request_timeout_ms, cooldown_seconds, circuit_failure_threshold, circuit_window_seconds, circuit_cooldown_seconds, retry_policy, updated_at`) | `200`, `503` (if no active row), std admin |
| `PATCH /admin/v1/routing` (`VERIFIED`) | `routing.routes.ts:44-51`, `admin.schema.ts:231-244` | Strict JSON, all opt: `selection_strategy` (`priority`\|`round_robin`\|`least_recently_used`\|`least_observed_usage`), `free_only` (`bool`), `auto_routing_enabled` (`bool`), `max_total_attempts` (`1..5`), `max_per_provider_attempts` (`1..2`), `request_timeout_ms` (`5000..120000`, `<= verified platform cap`), `cooldown_seconds` (`5..86400`), `circuit_failure_threshold` (`1..50`), `circuit_window_seconds` (`60..3600`), `circuit_cooldown_seconds` (`30..3600`). | `200`: `{ "data": RoutingPolicyDto }` | `200`, `400`, `413`, `422`, std admin |
| `GET /admin/v1/usage/summary` (`VERIFIED` w/ caveat) | `usage.routes.ts:15-51`, `usage.repository.ts:300-367` | Query opt: `?group_by=provider\|model\|credential\|day` (default `provider`), `?since=<ms>` *(Caveat: `since` is ONLY applied when `group_by=model`; silently ignored for `provider`, `credential`, `day`!)* | `200`: `{ "data": { "group_by": string, "source": "local_d1_observed", "coverage": "provider_attempts_usage_events" \| "provider_attempts_usage_daily", "items": Record<string, unknown>[] } }` | `200`, `422` (invalid `group_by` or `since`), std admin |
| `GET /admin/v1/usage/events` (`VERIFIED`) | `usage.routes.ts:53-58`, `validation.middleware.ts:111-148` | Query opt: `?limit=1..200` (default `50`), `?cursor=<created_at_ms>` | `200`: `{ "data": { "items": UsageEventRow[], "next_cursor": string \| null } }` | `200`, `422` (invalid `limit`/`cursor`), std admin |
| `GET /admin/v1/hosting` (`VERIFIED`) | `hosting.routes.ts:15-19`, `hosting-metrics.service.ts:137-233` | None | `200`: `{ "data": { "cloudflare_dashboard_url": "https://dash.cloudflare.com/", "analytics_configured": bool, "worker_requests": MetricEnvelope, "worker_errors": MetricEnvelope, "worker_cpu_p50_us": MetricEnvelope, "gateway_requests": MetricEnvelope, "d1_rows_written": MetricEnvelope (always `unavailable`), "kv_operations": MetricEnvelope (always `unavailable`), "isolate_pre_auth_diagnostic": MetricEnvelope, "plan": { "workers", "d1", "kv" } } }` | `200`, std admin |
| `POST /admin/v1/hosting/refresh` (`VERIFIED` w/ mock) | `hosting.routes.ts:21-30`, `hosting-metrics.service.ts:18-135` | No body required. Subject to `metrics.refresh_interval_seconds` cooldown. | `200`: `{ "data": { "refresh": { "updated": bool, "reason"?: string }, "report": HostingReport } }` | `200`, std admin |
| `GET /admin/v1/alerts` (`VERIFIED`) | `alerts.routes.ts:21-28` | Query opt: `?open=true\|1` (or `?only_open=true\|1`), `?limit=1..200` (default `50`). *(Ignores `cursor`)* | `200`: `{ "data": AlertEventRow[] }` *(Flat array, NOT `{ items, next_cursor }`)* | `200`, `422` (`limit`), std admin |
| `POST /admin/v1/alerts/:id/ack` & `/acknowledge` (`VERIFIED`) | `alerts.routes.ts:30-48` | Path `:id` | `200`: `{ "data": { "acknowledged": true, "id": string } }` | `200`, `404`, std admin |
| `POST /admin/v1/alerts/:id/resolve` (`VERIFIED`) | `alerts.routes.ts:50-65` | Path `:id` | `200`: `{ "data": { "resolved": true, "id": string } }` | `200`, `404`, std admin |
| `PATCH /admin/v1/alerts/thresholds` (`VERIFIED`) | `alerts.routes.ts:67-77`, `admin.schema.ts:246-262` | Strict JSON, all req (`int 1..100`, non-decreasing `notice <= warning <= critical <= emergency <= limit`): `notice, warning, critical, emergency, limit`. | `200`: `{ "data": { "notice", "warning", "critical", "emergency", "limit" } }` | `200`, `400`, `413`, `422`, std admin |
| `GET /admin/v1/settings` (`VERIFIED`) | `settings.routes.ts:13-17` | None | `200`: `{ "data": Record<string, unknown> }` (all 29 keys parsed from JSON) | `200`, std admin |
| `PATCH /admin/v1/settings` (`VERIFIED`) | `settings.routes.ts:19-29`, `admin.schema.ts:264-298`, `settings.service.ts:93-255` | Strict JSON: `{ "updates": Record<EditableKey, unknown> }` (27 keys allowed; atomic `db.batch()`; `security.provider_host_allowlist` validates public suffixes & <=100 entries; `gateway.stream_max_duration_ms` clamped by verified `platform.max_stream_duration_ms`). | `200`: `{ "data": Record<string, unknown> }` (full updated settings map) | `200`, `400`, `413`, `422`, std admin |
| `GET /admin/v1/backup/export` (`VERIFIED`) | `backup.routes.ts:12-19`, `backup.service.ts:45-126` | None. Exports non-secret config only (no provider secrets, no `key_hash`). | `200`: `{ "data": { "schema_version": 1, "exported_at": number, "providers": [...], "fallback_groups": [...], "models": [...], "routing_policy": {...}, "settings": {...}, "gateway_client_labels": [...] } }` | `200`, std admin |
| `POST /admin/v1/backup/import` (`VERIFIED`) | `backup.routes.ts:21-31`, `admin.schema.ts:300-372`, `backup.service.ts:128-519` | Query opt: `?dry_run=true\|1\|false` (default `false`), `?allow_allowlist_change=true\|1\|false` (default `false`). Body: `BackupImportSchema` (`schema_version: 1`, optional `exported_at, providers, fallback_groups, models, routing_policy, settings, gateway_client_labels`). Atomic single `db.batch()`. *(Does NOT restore keys/secrets).* | `200`: `{ "data": { "dry_run": bool, "providers_count": number, "fallback_groups_count": number, "models_count": number, "has_routing_policy": bool, "settings_count": number } }` | `200`, `400`, `403 forbidden` (allowlist changed without `allow_allowlist_change=true`), `409`, `413`, `422`, std admin |
| `GET /admin/v1/audit` (`VERIFIED`) | `audit.routes.ts:12-36`, `validation.middleware.ts:111-148` | Query opt: `?limit=1..200` (default `50`), `?cursor=<created_at_ms>` | `200`: `{ "data": { "items": Array<{ id, actor, action, resource_type, resource_id, safe_metadata, created_at }>, "next_cursor": string \| null } }` | `200`, `422`, std admin |

---

## 4. Missing, Undocumented & Unverified Endpoints

| Endpoint / Capability | Status | Explanation / Evidence |
|---|---|---|
| User Auth (`/auth/register`, `/auth/login`, `/auth/refresh`, `/admin/v1/logout`) | **NOT IMPLEMENTED** | Excluded by v1 spec (`docs/00-master-spec.md:59,278-279`). Only static `OWNER_ADMIN_TOKEN_HASH` (`rna_...`) verification exists (`session.routes.ts`). |
| Paginated Gateway Request History (`GET /admin/v1/requests` or `/usage/requests`) | **NOT IMPLEMENTED** | Only latest 10 `gateway_requests` rows appear in `GET /admin/v1/dashboard` (`dashboard.routes.ts:48`). `/usage/events` returns provider attempts (`usage_events`), not client requests (`gateway_requests`). |
| Admin API Playground (`/admin/v1/playground` or admin chat test) | **NOT IMPLEMENTED** | Forbidden by `docs/00-master-spec.md` §0 Rule 13 & §5 (`Mobile App Policy` — no chat UI/prompt composer). |
| Encrypted Full Backup (`rnbackup1...` export/import with password) | **NOT IMPLEMENTED** | Planned in `docs/05-security.md:246-251` and `docs/10-roadmap.md:173`; `backup.routes.ts` only implements non-secret JSON export/import. |
| Credential Encryption Key Re-Encryption (`POST /admin/v1/credentials/reencrypt`) | **NOT IMPLEMENTED** | Planned in `docs/05-security.md:107-115`; `EncryptionService` reads `v1`/`v2` env keys, but no batch re-encryption endpoint exists. |
| API Key Metadata Update (`PATCH /admin/v1/keys/:id`) | **NOT IMPLEMENTED** | `keys.routes.ts` supports list/create/revoke/delete/rotate only; cannot edit `label`, `enabled`, or `rate_limit_per_min` without rotating. |
| Provider Circuit Reset (`POST /admin/v1/providers/:id/reset-health`) | **NOT IMPLEMENTED** | `CredentialUpdateSchema` supports `reset_health`, while `ProviderUpdateSchema` (`admin.schema.ts:64-78`) does not. |
| Single Model / Single Credential Detail (`GET /admin/v1/models/:id`, `/credentials/:id`) | **NOT IMPLEMENTED** | Must filter/select from list endpoints or `/dashboard`. |
| Other OpenAI Endpoints (`/v1/responses`, `/v1/embeddings`, `/v1/images/*`, `/v1/audio/*`) | **NOT IMPLEMENTED** | Excluded in v1 (`docs/03-api-contract.md:518`); returns `404 not_found`. |
| Live Upstream Provider API Integration (`OpenRouter`, `Groq`, `Gemini`, `Cerebras`) | **NOT VERIFIED** | Verified only with mock JSON/SSE fixtures in `backend/tests/fixtures/providers/`; real third-party API calls await Phase 3 keys. |

### 4.1 Discrepancies Between Phase 1 Docs and Phase 2 Implementation (`VERIFIED`)
1. **Pagination shape (`docs/03-api-contract.md:508` vs `audit.routes.ts:35` & `usage.service.ts:51-54`):** Docs specify `{ data: [...], pagination: { next_cursor } }`, whereas actual code returns `{ data: { items: [...], next_cursor } }` for `/audit` and `/usage/events`, and flat `{ data: [...] }` for `/alerts`.
2. **`GET /admin/v1/session` (`docs/03-api-contract.md:346` vs `session.routes.ts:11-24`):** Docs mention returning `gateway_base_url`; actual `/session` omits `gateway_base_url` (only `/dashboard` returns it).
3. **`GET /admin/v1/dashboard` (`docs/07-monitoring.md:221-255` vs `dashboard.routes.ts:78-156`):** Docs show summary count objects and `recent_requests` containing `provider` & `tokens_total`; actual code returns full DTO arrays (`providers`, `credentials`, `keys`, `groups`, `models`), omits `environment`/`version`/`last_health_check_at`/`last_metrics_refresh_at`/`stale`, and omits `provider` & `tokens_total` in `recent_requests`.
4. **Undocumented Implemented Endpoints (`docs/03-api-contract.md:344-388`):** `GET /admin/v1/quotas`, `POST /admin/v1/hosting/refresh`, `POST /admin/v1/alerts/:id/acknowledge` (alias), and `DELETE /admin/v1/keys/:id` (revoke alias) exist in code even though absent from the §7.1 table.
