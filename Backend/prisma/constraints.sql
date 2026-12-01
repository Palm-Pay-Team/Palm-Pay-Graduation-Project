
ALTER TABLE "Wallet"
    ADD CONSTRAINT "chk_wallet_balance_non_negative" CHECK ("balance" >= 0),
  ADD CONSTRAINT "chk_wallet_version_non_negative" CHECK ("version" >= 0);

ALTER TABLE "User"
    ADD CONSTRAINT "chk_user_per_tx_limit_positive" CHECK ("perTxLimit" > 0),
  ADD CONSTRAINT "chk_user_daily_limit_positive" CHECK ("dailyLimit" >= "perTxLimit"),
  ADD CONSTRAINT "chk_user_failed_login_non_negative" CHECK ("failedLoginAttempts" >= 0),
  ADD CONSTRAINT "chk_user_pin_failed_non_negative" CHECK ("pinFailedAttempts" >= 0);

ALTER TABLE "PaymentSession"
    ADD CONSTRAINT "chk_session_amount_positive" CHECK ("amount" > 0),
  ADD CONSTRAINT "chk_session_pin_attempts_non_negative" CHECK ("pinAttempts" >= 0);

ALTER TABLE "Transaction"
    ADD CONSTRAINT "chk_transaction_amount_positive" CHECK ("amount" > 0);

ALTER TABLE "FusionConfig"
    ADD CONSTRAINT "chk_fusion_weights_valid" CHECK ("wPalmprint" >= 0 AND "wVein" >= 0),
  ADD CONSTRAINT "chk_fusion_thresholds_range" CHECK (
    "thresholdFused" >= 0 AND "thresholdFused" <= 1 AND
    "minLiveness" >= 0 AND "minLiveness" <= 1 AND
    "minQuality" >= 0 AND "minQuality" <= 1
  ),
  ADD CONSTRAINT "chk_fusion_pin_above_positive" CHECK ("pinRequiredAbove" >= 0),
  ADD CONSTRAINT "chk_fusion_ttl_positive" CHECK ("sessionTtlSeconds" > 0);

-- 2. Partial Unique Index: one active template per (user + modality + hand + sample)
DROP INDEX IF EXISTS "uq_active_biometric_template_per_modality";
DROP INDEX IF EXISTS "uq_active_biometric_template_per_modality_sample";
DROP INDEX IF EXISTS "uq_active_biometric_template_per_hand";

CREATE UNIQUE INDEX "uq_active_biometric_template_per_hand"
    ON "BiometricTemplate" ("userId", "modality", "hand", "sampleIndex")
    WHERE "isActive" = true;

-- 3. Only one active FusionConfig at a time
DROP INDEX IF EXISTS "uq_fusion_config_single_active";

CREATE UNIQUE INDEX "uq_fusion_config_single_active"
    ON "FusionConfig" ("isActive") WHERE "isActive" = true;

 CREATE OR REPLACE FUNCTION prevent_update_or_delete()
RETURNS TRIGGER AS $$
BEGIN
  RAISE EXCEPTION 'Operation % on table % is not allowed: ledger/audit records are append-only', TG_OP, TG_TABLE_NAME;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trg_wallet_ledger_no_update" ON "WalletLedger";
CREATE TRIGGER "trg_wallet_ledger_no_update"
    BEFORE UPDATE ON "WalletLedger"
    FOR EACH ROW
    EXECUTE FUNCTION prevent_update_or_delete();

DROP TRIGGER IF EXISTS "trg_wallet_ledger_no_delete" ON "WalletLedger";
CREATE TRIGGER "trg_wallet_ledger_no_delete"
    BEFORE DELETE ON "WalletLedger"
    FOR EACH ROW
    EXECUTE FUNCTION prevent_update_or_delete();

DROP TRIGGER IF EXISTS "trg_audit_log_no_update" ON "AuditLog";
CREATE TRIGGER "trg_audit_log_no_update"
    BEFORE UPDATE ON "AuditLog"
    FOR EACH ROW
    EXECUTE FUNCTION prevent_update_or_delete();

DROP TRIGGER IF EXISTS "trg_audit_log_no_delete" ON "AuditLog";
CREATE TRIGGER "trg_audit_log_no_delete"
    BEFORE DELETE ON "AuditLog"
    FOR EACH ROW
    EXECUTE FUNCTION prevent_update_or_delete();