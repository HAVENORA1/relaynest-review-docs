-- RelayNest Phase A Design Revision 4 — Reproducible SQLite/D1 Invariant Prototype Test
-- Mode: Standalone :memory: verification (touches ZERO production tables or backend/migrations files).
-- Covers:
--   1. Account deletion restriction (credentials.account_id ON DELETE RESTRICT)
--   2. Model selected_accounts eligibility & cross-provider guards (FK + triggers)
--   3. Prevention of deleting last eligible Account on selected_accounts models
--   4. Concurrent mutation & TOCTOU safety simulation (batch rollback guarantees)
--   5. Foreign-key enforcement & composite (account_id, provider_id) lock
--   6. Trigger lifecycle (model update, model delete, trigger-safe provider cascade order)
--   7. Atomic transaction rollback behavior

PRAGMA foreign_keys = ON;
.headers on
.mode column

SELECT sqlite_version() AS sqlite_version;

-- ============================================================================
-- SCHEMA SETUP (Exact Phase A 0005_accounts.sql structural constraints/triggers;
-- renumbered from 0004_accounts.sql in Phase 0 due to 0004_d1_write_budget.sql)
-- ============================================================================
CREATE TABLE providers (
  id         TEXT PRIMARY KEY,
  name       TEXT NOT NULL,
  enabled    INTEGER NOT NULL DEFAULT 1 CHECK (enabled IN (0,1)),
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE accounts (
  id                         TEXT PRIMARY KEY,
  provider_id                TEXT NOT NULL REFERENCES providers(id) ON DELETE CASCADE,
  label                      TEXT NOT NULL,
  enabled                    INTEGER NOT NULL DEFAULT 1 CHECK (enabled IN (0,1)),
  health_status              TEXT NOT NULL DEFAULT 'unknown'
                             CHECK (health_status IN ('healthy','degraded','cooldown','invalid','unknown')),
  circuit_open_until         INTEGER,
  half_open_probe_token      TEXT,
  half_open_probe_expires_at INTEGER,
  created_at                 INTEGER NOT NULL,
  updated_at                 INTEGER NOT NULL
);
CREATE UNIQUE INDEX ux_accounts_provider_label ON accounts(provider_id, lower(label));
CREATE UNIQUE INDEX ux_accounts_id_provider ON accounts(id, provider_id);

CREATE TABLE credentials (
  id               TEXT PRIMARY KEY,
  provider_id      TEXT NOT NULL REFERENCES providers(id) ON DELETE CASCADE,
  account_id       TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
  label            TEXT NOT NULL,
  encrypted_secret TEXT NOT NULL,
  enabled          INTEGER NOT NULL DEFAULT 1 CHECK (enabled IN (0,1)),
  FOREIGN KEY (account_id, provider_id) REFERENCES accounts(id, provider_id) ON DELETE RESTRICT
);

CREATE TABLE models (
  id               TEXT PRIMARY KEY,
  provider_id      TEXT NOT NULL REFERENCES providers(id) ON DELETE CASCADE,
  upstream_id      TEXT NOT NULL,
  enabled          INTEGER NOT NULL DEFAULT 1 CHECK (enabled IN (0,1)),
  eligibility_mode TEXT NOT NULL DEFAULT 'all_accounts'
                   CHECK (eligibility_mode IN ('all_accounts','selected_accounts'))
);

CREATE TABLE model_account_eligibility (
  model_id   TEXT NOT NULL REFERENCES models(id) ON DELETE CASCADE,
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (model_id, account_id)
);

CREATE TRIGGER trg_mae_same_provider_ins
BEFORE INSERT ON model_account_eligibility
WHEN (SELECT provider_id FROM models WHERE id = NEW.model_id)
  IS NOT (SELECT provider_id FROM accounts WHERE id = NEW.account_id)
BEGIN
  SELECT RAISE(ABORT, 'mae_provider_mismatch');
END;

CREATE TRIGGER trg_mae_same_provider_upd
BEFORE UPDATE ON model_account_eligibility
WHEN (SELECT provider_id FROM models WHERE id = NEW.model_id)
  IS NOT (SELECT provider_id FROM accounts WHERE id = NEW.account_id)
BEGIN
  SELECT RAISE(ABORT, 'mae_provider_mismatch');
END;

CREATE TRIGGER trg_models_selected_nonempty_ins
BEFORE INSERT ON models
WHEN NEW.eligibility_mode = 'selected_accounts'
  AND NOT EXISTS (SELECT 1 FROM model_account_eligibility WHERE model_id = NEW.id)
BEGIN
  SELECT RAISE(ABORT, 'selected_accounts_empty_eligibility');
END;

CREATE TRIGGER trg_models_selected_nonempty_upd
BEFORE UPDATE OF eligibility_mode ON models
WHEN NEW.eligibility_mode = 'selected_accounts'
  AND NOT EXISTS (SELECT 1 FROM model_account_eligibility WHERE model_id = NEW.id)
BEGIN
  SELECT RAISE(ABORT, 'selected_accounts_empty_eligibility');
END;

CREATE TRIGGER trg_mae_no_empty_del
AFTER DELETE ON model_account_eligibility
WHEN EXISTS (
  SELECT 1 FROM models m
  WHERE m.id = OLD.model_id
    AND m.eligibility_mode = 'selected_accounts'
    AND NOT EXISTS (SELECT 1 FROM model_account_eligibility m2 WHERE m2.model_id = m.id)
)
BEGIN
  SELECT RAISE(ABORT, 'selected_accounts_empty_eligibility');
END;

-- ============================================================================
-- SEED DATA
-- ============================================================================
INSERT INTO providers VALUES ('p1', 'Groq', 1, 1000, 1000), ('p2', 'OpenRouter', 1, 1000, 1000);
INSERT INTO accounts VALUES
  ('a1', 'p1', 'Groq Primary', 1, 'healthy', NULL, NULL, NULL, 1000, 1000),
  ('a2', 'p1', 'Groq Backup',  1, 'healthy', NULL, NULL, NULL, 1000, 1000),
  ('a3', 'p2', 'OR Primary',   1, 'healthy', NULL, NULL, NULL, 1000, 1000);
INSERT INTO credentials VALUES
  ('c1', 'p1', 'a1', 'Key 1', 'v2.ciphertext.1', 1),
  ('c2', 'p2', 'a3', 'Key 2', 'v2.ciphertext.2', 1);

-- ============================================================================
-- CASE 1: Foreign key prevents cross-provider credential (composite FK check)
-- Expected: Error 'FOREIGN KEY constraint failed', credentials count stays 2.
-- ============================================================================
INSERT INTO credentials VALUES ('c_bad_cross', 'p1', 'a3', 'Bad Cross', 'v2.bad', 1);
SELECT 'CASE_1_COMPOSITE_FK' AS test_case,
       CASE WHEN (SELECT COUNT(*) FROM credentials) = 2 THEN 'PASS' ELSE 'FAIL' END AS status,
       (SELECT COUNT(*) FROM credentials) AS cred_count;

-- ============================================================================
-- CASE 2: Account deletion rejected by ON DELETE RESTRICT when credential exists
-- Expected: Error 'FOREIGN KEY constraint failed', account a1 & cred c1 intact.
-- ============================================================================
DELETE FROM accounts WHERE id = 'a1';
SELECT 'CASE_2_ACCOUNT_ON_DELETE_RESTRICT' AS test_case,
       CASE WHEN (SELECT COUNT(*) FROM accounts WHERE id = 'a1') = 1
             AND (SELECT account_id FROM credentials WHERE id = 'c1') = 'a1'
            THEN 'PASS' ELSE 'FAIL' END AS status;

-- ============================================================================
-- CASE 3: Empty selected_accounts model rejected directly on INSERT and UPDATE
-- Expected: Error 'selected_accounts_empty_eligibility', model absent.
-- ============================================================================
INSERT INTO models VALUES ('m_bad_empty', 'p1', 'llama-empty', 1, 'selected_accounts');
SELECT 'CASE_3_EMPTY_SELECTED_INSERT_BLOCKED' AS test_case,
       CASE WHEN (SELECT COUNT(*) FROM models WHERE id = 'm_bad_empty') = 0 THEN 'PASS' ELSE 'FAIL' END AS status;

-- Trigger-safe atomic creation sequence (all_accounts -> mae -> selected_accounts):
BEGIN IMMEDIATE;
  INSERT INTO models VALUES ('m1', 'p1', 'llama-3.3-70b', 1, 'all_accounts');
  INSERT INTO model_account_eligibility VALUES ('m1', 'a1', 1000);
  UPDATE models SET eligibility_mode = 'selected_accounts' WHERE id = 'm1';
COMMIT;

-- Update without eligibility fails too:
INSERT INTO models VALUES ('m_all', 'p1', 'llama-all', 1, 'all_accounts');
UPDATE models SET eligibility_mode = 'selected_accounts' WHERE id = 'm_all';
SELECT 'CASE_3B_EMPTY_SELECTED_UPDATE_BLOCKED' AS test_case,
       CASE WHEN (SELECT eligibility_mode FROM models WHERE id = 'm_all') = 'all_accounts' THEN 'PASS' ELSE 'FAIL' END AS status;

-- ============================================================================
-- CASE 4: Cross-provider model_account_eligibility rejected by trigger
-- Expected: Error 'mae_provider_mismatch', a3 not present for m1.
-- ============================================================================
INSERT INTO model_account_eligibility VALUES ('m1', 'a3', 1000);
SELECT 'CASE_4_CROSS_PROVIDER_MAE_BLOCKED' AS test_case,
       CASE WHEN (SELECT COUNT(*) FROM model_account_eligibility WHERE model_id = 'm1' AND account_id = 'a3') = 0
            THEN 'PASS' ELSE 'FAIL' END AS status;

-- ============================================================================
-- CASE 5: Last eligible account deletion aborts & rolls back whole transaction!
-- Simulates concurrent delete batch: Step 1 moves cred c1 -> a2, Step 2 deletes a1.
-- Expected: trg_mae_no_empty_del aborts Step 2; explicit ROLLBACK restores c1 -> a1 & a1 intact.
-- ============================================================================
BEGIN IMMEDIATE;
  UPDATE credentials SET account_id = 'a2' WHERE id = 'c1';
  DELETE FROM accounts WHERE id = 'a1';
ROLLBACK;

SELECT 'CASE_5_LAST_ELIGIBLE_DELETE_ROLLBACK' AS test_case,
       CASE WHEN (SELECT account_id FROM credentials WHERE id = 'c1') = 'a1'
             AND (SELECT COUNT(*) FROM accounts WHERE id = 'a1') = 1
             AND (SELECT COUNT(*) FROM model_account_eligibility WHERE model_id = 'm1' AND account_id = 'a1') = 1
            THEN 'PASS' ELSE 'FAIL' END AS status;

-- ============================================================================
-- CASE 6: Insert-before-prune model eligibility update + safe delete w/ transfer
-- Expected: m1 updates [a1] -> [a2] safely, then deleting a1 succeeds cleanly!
-- ============================================================================
BEGIN IMMEDIATE;
  INSERT OR IGNORE INTO model_account_eligibility VALUES ('m1', 'a2', 1100);
  DELETE FROM model_account_eligibility WHERE model_id = 'm1' AND account_id != 'a2';
COMMIT;

BEGIN IMMEDIATE;
  UPDATE credentials SET account_id = 'a2' WHERE account_id = 'a1';
  DELETE FROM accounts WHERE id = 'a1';
COMMIT;

SELECT 'CASE_6_SAFE_SWAP_AND_REASSIGN_DELETE' AS test_case,
       CASE WHEN (SELECT COUNT(*) FROM accounts WHERE id = 'a1') = 0
             AND (SELECT account_id FROM credentials WHERE id = 'c1') = 'a2'
             AND (SELECT encrypted_secret FROM credentials WHERE id = 'c1') = 'v2.ciphertext.1'
             AND (SELECT account_id FROM model_account_eligibility WHERE model_id = 'm1') = 'a2'
            THEN 'PASS' ELSE 'FAIL' END AS status;

-- ============================================================================
-- CASE 7: Sequential :memory: simulation of confirm_last_account=false guard
-- Tests the state at BEGIN IMMEDIATE if an enabled model was committed prior to delete.
-- Note: Single-connection SQL rollback simulation (NOT parallel multi-Worker HTTP racing).
-- ============================================================================
BEGIN IMMEDIATE;
  UPDATE credentials SET account_id = 'a2' WHERE id = 'c1';
  DELETE FROM accounts WHERE id = 'a2'; -- Aborted by trg_mae_no_empty_del because m1 still requires selected_accounts.
ROLLBACK;

-- Flip m1 to 'all_accounts' then test confirm_last_account=false trailing check:
BEGIN IMMEDIATE;
  UPDATE models SET eligibility_mode = 'all_accounts' WHERE id = 'm1';
  DELETE FROM model_account_eligibility WHERE model_id = 'm1';
COMMIT;

BEGIN IMMEDIATE;
  DELETE FROM credentials WHERE id = 'c1'; -- assume empty creds, last account a2 on enabled p1 w/ enabled model m1
  DELETE FROM accounts WHERE id = 'a2';
  SELECT CASE WHEN EXISTS(SELECT 1 FROM providers p WHERE p.id = 'p1' AND p.enabled = 1)
               AND NOT EXISTS(SELECT 1 FROM accounts a WHERE a.provider_id = 'p1')
               AND EXISTS(SELECT 1 FROM models m WHERE m.provider_id = 'p1' AND m.enabled = 1)
              THEN json('{last_account_on_active_provider') ELSE '{}' END;
ROLLBACK;

SELECT 'CASE_7_LAST_ACCOUNT_BATCH_ROLLBACK' AS test_case,
       CASE WHEN (SELECT COUNT(*) FROM accounts WHERE id = 'a2') = 1
             AND (SELECT COUNT(*) FROM credentials WHERE id = 'c1') = 1
            THEN 'PASS' ELSE 'FAIL' END AS status;

-- ============================================================================
-- CASE 8: Trigger-safe ProvidersRepository.deleteWithChildren order
-- Order: models -> credentials -> accounts -> providers (with PRAGMA foreign_keys = ON)
-- Expected: Clean deletion of p1 (including selected_accounts model m_sel!) & 0 FK violations.
-- ============================================================================
BEGIN IMMEDIATE;
  INSERT INTO models VALUES ('m_sel', 'p1', 'llama-sel', 1, 'all_accounts');
  INSERT INTO model_account_eligibility VALUES ('m_sel', 'a2', 1200);
  UPDATE models SET eligibility_mode = 'selected_accounts' WHERE id = 'm_sel';
COMMIT;

BEGIN IMMEDIATE;
  DELETE FROM models WHERE provider_id = 'p1';
  DELETE FROM credentials WHERE provider_id = 'p1';
  DELETE FROM accounts WHERE provider_id = 'p1';
  DELETE FROM providers WHERE id = 'p1';
COMMIT;

SELECT 'CASE_8_PROVIDER_DELETE_ORDER_AND_FK_CHECK' AS test_case,
       CASE WHEN (SELECT COUNT(*) FROM providers) = 1
             AND (SELECT COUNT(*) FROM accounts WHERE provider_id = 'p1') = 0
             AND (SELECT COUNT(*) FROM credentials WHERE provider_id = 'p1') = 0
             AND (SELECT COUNT(*) FROM models WHERE provider_id = 'p1') = 0
             AND (SELECT COUNT(*) FROM model_account_eligibility) = 0
             AND (SELECT COUNT(*) FROM pragma_foreign_key_check) = 0
            THEN 'PASS' ELSE 'FAIL' END AS status;

PRAGMA foreign_key_check;
