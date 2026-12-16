-- Durable reconciliation scheduling and crash recovery for existing top-ups.
-- No financial records, balances, or ledger entries are deleted or modified.
ALTER TABLE "wallet_top_up_requests"
  ADD COLUMN "nextReconcileAt" TIMESTAMP(3),
  ADD COLUMN "reconcileFailures" INTEGER NOT NULL DEFAULT 0;

UPDATE "wallet_top_up_requests"
SET "nextReconcileAt" = CURRENT_TIMESTAMP
WHERE "provider" = 'SEPAY'
  AND "status" IN ('CREATED', 'PENDING_PAYMENT', 'EXPIRED', 'FAILED')
  AND "resultCode" IS DISTINCT FROM -2;

ALTER TABLE "wallet_top_up_requests"
  ALTER COLUMN "nextReconcileAt" SET DEFAULT CURRENT_TIMESTAMP;

CREATE INDEX "wallet_top_up_requests_provider_nextReconcileAt_id_idx"
  ON "wallet_top_up_requests" ("provider", "nextReconcileAt", "id");
