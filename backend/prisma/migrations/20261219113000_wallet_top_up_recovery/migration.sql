ALTER TABLE "wallet_top_up_requests"
  ADD COLUMN "reconcileLeaseUntil" TIMESTAMP(3),
  ADD COLUMN "lastReconcileRequestedAt" TIMESTAMP(3),
  ADD COLUMN "lastReconciledAt" TIMESTAMP(3),
  ADD COLUMN "lastReconcileOutcome" TEXT;

CREATE TABLE "wallet_top_up_incidents" (
  "id" TEXT NOT NULL,
  "dedupeKey" TEXT NOT NULL,
  "topUpId" TEXT,
  "walletId" TEXT,
  "invoiceNumber" TEXT,
  "externalTransactionId" TEXT,
  "reasonCode" TEXT NOT NULL,
  "status" TEXT NOT NULL DEFAULT 'OPEN',
  "reportedAmount" INTEGER,
  "reportedAt" TIMESTAMP(3),
  "userNote" TEXT,
  "claimedBy" TEXT,
  "reviewedBy" TEXT,
  "resolutionCode" TEXT,
  "resolutionNote" TEXT,
  "resolvedAt" TIMESTAMP(3),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "wallet_top_up_incidents_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "wallet_top_up_incidents_status_check" CHECK ("status" IN ('OPEN','IN_REVIEW','RESOLVED','REJECTED')),
  CONSTRAINT "wallet_top_up_incidents_topUpId_fkey" FOREIGN KEY ("topUpId") REFERENCES "wallet_top_up_requests"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "wallet_top_up_incidents_walletId_fkey" FOREIGN KEY ("walletId") REFERENCES "provider_wallets"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE UNIQUE INDEX "wallet_top_up_incidents_dedupeKey_key" ON "wallet_top_up_incidents"("dedupeKey");
CREATE INDEX "wallet_top_up_incidents_status_createdAt_idx" ON "wallet_top_up_incidents"("status", "createdAt");
CREATE INDEX "wallet_top_up_incidents_topUpId_status_idx" ON "wallet_top_up_incidents"("topUpId", "status");
CREATE INDEX "wallet_top_up_incidents_walletId_createdAt_idx" ON "wallet_top_up_incidents"("walletId", "createdAt");
CREATE INDEX "wallet_top_up_incidents_invoiceNumber_idx" ON "wallet_top_up_incidents"("invoiceNumber");
CREATE INDEX "wallet_top_up_incidents_externalTransactionId_idx" ON "wallet_top_up_incidents"("externalTransactionId");

-- Historical review events are durable evidence. Import as OPEN, never credit.
-- Event IDs already provide stable deduplication across retries.
INSERT INTO "wallet_top_up_incidents" (
  "id", "dedupeKey", "topUpId", "walletId", "invoiceNumber", "externalTransactionId",
  "reasonCode", "reportedAmount", "createdAt", "updatedAt"
)
SELECT a."id", a."id", t."id", t."walletId", COALESCE(t."orderId", a."resourceId"),
  a."metadata"->>'transactionId', COALESCE(a."metadata"->>'reason', 'LEGACY_REVIEW'),
  CASE WHEN (a."metadata"->>'amount') ~ '^[0-9]{1,9}$' THEN (a."metadata"->>'amount')::integer ELSE NULL END,
  a."createdAt", CURRENT_TIMESTAMP
FROM "audit_logs" a
LEFT JOIN "wallet_top_up_requests" t ON t."id" = a."resourceId"
WHERE a."resourceType" = 'SePayPayment' AND a."action" = 'SEPAY_REVIEW_REQUIRED'
ON CONFLICT ("dedupeKey") DO NOTHING;

-- A legacy review flag without a matching audit event still needs attention.
-- Do not infer a verified capture or change a balance from that flag alone.
INSERT INTO "wallet_top_up_incidents" (
  "id", "dedupeKey", "topUpId", "walletId", "invoiceNumber", "externalTransactionId",
  "reasonCode", "reportedAmount", "createdAt", "updatedAt"
)
SELECT t."id", 'legacy-review:' || t."id", t."id", t."walletId", t."orderId", t."sepayTransId",
  'LEGACY_REVIEW', t."amount", t."updatedAt", CURRENT_TIMESTAMP
FROM "wallet_top_up_requests" t
WHERE t."resultCode" = -2
  AND NOT EXISTS (SELECT 1 FROM "wallet_top_up_incidents" i WHERE i."topUpId" = t."id")
ON CONFLICT DO NOTHING;
