


ALTER TABLE "User"
    ADD CONSTRAINT "chk_user_per_tx_limit_positive" CHECK ("perTxLimit" > 0),
  ADD CONSTRAINT "chk_user_daily_limit_positive" CHECK ("dailyLimit" >= "perTxLimit"),
  ADD CONSTRAINT "chk_user_failed_login_non_negative" CHECK ("failedLoginAttempts" >= 0),
  ADD CONSTRAINT "chk_user_pin_failed_non_negative" CHECK ("pinFailedAttempts" >= 0);

ALTER TABLE "PaymentSession"
    ADD CONSTRAINT "chk_session_amount_positive" CHECK ("amount" > 0),
  ADD CONSTRAINT "chk_session_pin_attempts_non_negative" CHECK ("pinAttempts" >= 0);

ALTER TABLE "Transaction"
    ADD CONSTRAINT "chk_transaction_amount_positive" CHECK ("amount" > 0),
  ADD CONSTRAINT "chk_tx_balance_after_ok" CHECK ("balanceAfter" IS NULL OR "balanceAfter" BETWEEN 0 AND 9000000000000000),
  ADD CONSTRAINT "chk_tx_success_has_balance" CHECK ("status" IN ('PENDING','FAILED','CANCELLED') OR "balanceAfter" IS NOT NULL);
ALTER TABLE "Transaction"
    ADD CONSTRAINT "chk_refund_requires_original"
        CHECK ("type" <> 'REFUND' OR "originalTransactionId" IS NOT NULL);

  ALTER TABLE "FusionConfig"
    ADD CONSTRAINT "chk_fusion_weights_valid" CHECK ("wPalmprint" >= 0 AND "wVein" >= 0),
  ADD CONSTRAINT "chk_fusion_thresholds_range" CHECK (
    "thresholdFused" >= 0 AND "thresholdFused" <= 1 AND
    "minLiveness" >= 0 AND "minLiveness" <= 1 AND
    "minQuality" >= 0 AND "minQuality" <= 1
  ),
  ADD CONSTRAINT "chk_fusion_pin_above_positive" CHECK ("pinRequiredAbove" >= 0),
  ADD CONSTRAINT "chk_fusion_ttl_positive" CHECK ("sessionTtlSeconds" > 0);

-- 2. Partial Unique Index: one active template per (user + modality + hand + role + sample)
CREATE UNIQUE INDEX "uq_active_biometric_template"
    ON "BiometricTemplate" ("userId", "modality", "hand", "role", "sampleIndex")
    WHERE "isActive" = true;

-- 3. Only one active FusionConfig at a time
DROP INDEX IF EXISTS "uq_fusion_config_single_active";

CREATE UNIQUE INDEX "uq_fusion_config_single_active"
    ON "FusionConfig" ("isActive") WHERE "isActive" = true;

 CREATE OR REPLACE FUNCTION prevent_update_or_delete()
RETURNS TRIGGER AS $$
BEGIN
  RAISE EXCEPTION 'Operation not allowed: audit records are append-only';
END;
$$ LANGUAGE plpgsql;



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
ALTER TABLE "PaymentCard"
    ADD CONSTRAINT "chk_card_last4_digits" CHECK ("last4" ~ '^[0-9]{4}$'),
    ADD CONSTRAINT "chk_card_exp_month" CHECK ("expMonth" BETWEEN 1 AND 12),
    ADD CONSTRAINT "chk_card_balance_non_negative" CHECK ("balance" BETWEEN 0 AND 9000000000000000),
    ADD CONSTRAINT "chk_card_removed_zero_balance" CHECK ("status" IN ('PENDING','ACTIVE','REJECTED') OR "balance" = 0);

CREATE UNIQUE INDEX "uq_card_single_default"
    ON "PaymentCard" ("userId") WHERE "isDefault" = true AND "removedAt" IS NULL;

CREATE UNIQUE INDEX "uq_one_refund_per_transaction"
    ON "Transaction" ("originalTransactionId") WHERE "type" = 'REFUND';

CREATE UNIQUE INDEX "uq_card_fingerprint_per_user"
    ON "PaymentCard" ("userId", "fingerprint") WHERE "removedAt" IS NULL;

DO $$
DECLARE t text;
BEGIN
FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
END LOOP;
END $$;
CREATE OR REPLACE FUNCTION protect_transaction() RETURNS trigger AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Transactions cannot be deleted';
END IF;
  IF NEW."amount" IS DISTINCT FROM OLD."amount"
     OR NEW."cardId" IS DISTINCT FROM OLD."cardId"
     OR NEW."type" IS DISTINCT FROM OLD."type" THEN
    RAISE EXCEPTION 'amount, cardId and type are immutable';
END IF;
RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "trg_transaction_protect" ON "Transaction";
CREATE TRIGGER "trg_transaction_protect"
    BEFORE UPDATE OR DELETE ON "Transaction"
  FOR EACH ROW EXECUTE FUNCTION protect_transaction();